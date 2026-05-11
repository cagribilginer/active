import json

import httpx

from app.services.redis_client import RedisClient
from app.utils import logging as log
from app.utils.errors import ExternalAPIError

_ROUTES_URL = "https://routes.googleapis.com/directions/v2:computeRoutes"
_TIMEOUT = 10.0
_CACHE_VERSION = "v1"
_CACHE_TTL_S = 600  # 10 minutes

_FIELD_MASK = (
    "routes.duration,routes.distanceMeters,"
    "routes.polyline.encodedPolyline,routes.routeLabels"
)


async def fetch_route_alternatives(
    origin: tuple[float, float],
    destination: tuple[float, float],
    mode: str,
    api_key: str,
    redis: RedisClient,
    max_alternatives: int = 2,
) -> list[dict]:
    """Fetch walking/transit/driving route alternatives from Google Routes API.

    Returns a list of route dicts, each containing:
        id, origin, destination, geometry (decoded waypoints),
        distance_meters, duration_seconds, encoded_polyline, type
    """
    if not api_key:
        log.TOOLS.warning("GOOGLE_ROUTES_API_KEY not configured, cannot fetch routes")
        return []

    cache_key = _cache_key(origin, destination, mode)

    try:
        cached = await redis.get_cached(cache_key)
        if cached is not None:
            return cached.get("routes", [])
    except Exception as exc:
        log.CACHE.warning(f"Redis unavailable for route cache: {exc}")

    travel_mode = _normalize_travel_mode(mode)

    body: dict = {
        "origin": {
            "location": {
                "latLng": {"latitude": origin[0], "longitude": origin[1]}
            }
        },
        "destination": {
            "location": {
                "latLng": {"latitude": destination[0], "longitude": destination[1]}
            }
        },
        "travelMode": travel_mode,
        "computeAlternativeRoutes": max_alternatives > 0,
        "routingPreference": "TRAFFIC_AWARE" if travel_mode == "DRIVE" else "ROUTING_PREFERENCE_UNSPECIFIED",
        # Lock in precision-5 encoded polyline so the mobile decoder never
        # receives precision-6 data (which decodes to coords off by 10× and
        # renders as a route crossing buildings).
        "polylineEncoding": "ENCODED_POLYLINE",
        "polylineQuality": "HIGH_QUALITY",
    }

    headers = {
        "X-Goog-Api-Key": api_key,
        "X-Goog-FieldMask": _FIELD_MASK,
        "Content-Type": "application/json",
    }

    async with httpx.AsyncClient(timeout=_TIMEOUT) as client:
        try:
            response = await client.post(_ROUTES_URL, headers=headers, json=body)
        except httpx.RequestError as exc:
            raise ExternalAPIError(f"Google Routes API request failed: {exc}") from exc

    if response.status_code >= 500:
        async with httpx.AsyncClient(timeout=_TIMEOUT) as client:
            try:
                response = await client.post(_ROUTES_URL, headers=headers, json=body)
            except httpx.RequestError as exc:
                raise ExternalAPIError(f"Google Routes API retry failed: {exc}") from exc
        if response.status_code >= 500:
            raise ExternalAPIError(
                f"Google Routes API returned {response.status_code}",
                {"status_code": response.status_code},
            )

    if response.status_code != 200:
        log.TOOLS.warning(
            f"Google Routes API non-200: {response.status_code} body={response.text[:200]}"
        )
        return []

    data = response.json()
    routes = _parse_routes_response(data, origin, destination)

    if routes:
        try:
            await redis.set_cached(cache_key, {"routes": routes}, ttl_seconds=_CACHE_TTL_S)
        except Exception as exc:
            log.CACHE.warning(f"Redis unavailable for route cache write: {exc}")

    log.TOOLS.info(
        f"Google Routes API returned {len(routes)} route(s) "
        f"from ({origin[0]:.4f},{origin[1]:.4f}) to ({destination[0]:.4f},{destination[1]:.4f})"
    )
    for r in routes:
        polyline_preview = r["encoded_polyline"][:30]
        log.TOOLS.debug(
            f"  route {r['id']} polyline_preview={polyline_preview!r} "
            f"len={len(r['encoded_polyline'])}"
        )
    return routes


def _parse_routes_response(
    data: dict, origin: tuple[float, float], destination: tuple[float, float]
) -> list[dict]:
    raw_routes = data.get("routes", [])
    routes: list[dict] = []

    for idx, raw in enumerate(raw_routes):
        encoded_polyline = raw.get("polyline", {}).get("encodedPolyline", "")
        if not encoded_polyline:
            continue

        duration_str = raw.get("duration", "0s")
        duration_seconds = _parse_duration(duration_str)
        distance_meters = raw.get("distanceMeters", 0)
        labels = raw.get("routeLabels", [])

        geometry = decode_polyline(encoded_polyline)

        routes.append({
            "id": f"route_{idx}",
            "origin": list(origin),
            "destination": list(destination),
            "geometry": geometry,
            "distance_meters": distance_meters,
            "duration_seconds": duration_seconds,
            "encoded_polyline": encoded_polyline,
            "type": "urban",
            "labels": labels,
        })

    return routes


def decode_polyline(encoded: str) -> list[tuple[float, float]]:
    """Decode a Google-encoded polyline string into a list of (lat, lng) tuples."""
    points: list[tuple[float, float]] = []
    index = 0
    lat = 0
    lng = 0
    length = len(encoded)

    while index < length:
        shift = 0
        result = 0
        while True:
            b = ord(encoded[index]) - 63
            index += 1
            result |= (b & 0x1F) << shift
            shift += 5
            if b < 0x20:
                break
        dlat = ~(result >> 1) if (result & 1) else (result >> 1)
        lat += dlat

        shift = 0
        result = 0
        while True:
            b = ord(encoded[index]) - 63
            index += 1
            result |= (b & 0x1F) << shift
            shift += 5
            if b < 0x20:
                break
        dlng = ~(result >> 1) if (result & 1) else (result >> 1)
        lng += dlng

        points.append((lat / 1e5, lng / 1e5))

    return points


def _parse_duration(duration_str: str) -> int:
    """Parse Google's duration format (e.g. '1234s') to integer seconds."""
    s = duration_str.strip()
    if s.endswith("s"):
        s = s[:-1]
    try:
        return int(s)
    except ValueError:
        return 0


def _normalize_travel_mode(mode: str) -> str:
    mapping = {
        "walk": "WALK",
        "transit": "TRANSIT",
        "drive": "DRIVE",
    }
    return mapping.get(mode.lower(), "WALK")


def _cache_key(origin: tuple[float, float], destination: tuple[float, float], mode: str) -> str:
    o = f"{origin[0]:.3f},{origin[1]:.3f}"
    d = f"{destination[0]:.3f},{destination[1]:.3f}"
    return f"route:{_CACHE_VERSION}:{o}:{d}:{mode.lower()}"
