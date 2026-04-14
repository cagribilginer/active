import hashlib
import json
import math
import re
from datetime import datetime

import httpx

from app.services.redis_client import RedisClient
from app.tools.base import Tool
from app.utils import logging as log
from app.utils.errors import ExternalAPIError

_PLACES_BASE_URL = "https://places.googleapis.com/v1/places"
_PLACES_SEARCH_NEARBY_URL = "https://places.googleapis.com/v1/places:searchNearby"
_PLACES_SEARCH_TEXT_URL = "https://places.googleapis.com/v1/places:searchText"
_PLACE_CACHE_VERSION = "v2"
_NEARBY_CACHE_VERSION = "v1"
_NEARBY_CACHE_TTL_S = 300  # 5 minutes — open_now / dynamic
_SEARCH_FIELD_MASK = (
    "places.id,places.displayName,places.formattedAddress,places.rating,"
    "places.userRatingCount,places.types,places.primaryType,"
    "places.primaryTypeDisplayName,places.priceLevel,places.location,"
    "places.currentOpeningHours.openNow"
)
_MAX_SEARCH_RADIUS_M = 5000
_DEFAULT_SEARCH_RADIUS_M = 500
_MAX_SEARCH_RESULTS = 10
_DEFAULT_SEARCH_RESULTS = 5
_FIELD_MASK = (
    "displayName,formattedAddress,rating,userRatingCount,types,primaryType,"
    "primaryTypeDisplayName,editorialSummary,regularOpeningHours,"
    "currentOpeningHours,priceLevel,priceRange,location,reviews,"
    "websiteUri,nationalPhoneNumber,accessibilityOptions,goodForChildren,"
    "goodForGroups,servesVegetarianFood,allowsDogs,restroom"
)


class PlacesTool(Tool):
    def __init__(self, redis_client: RedisClient, api_key: str) -> None:
        self._redis = redis_client
        self._api_key = api_key

    @property
    def name(self) -> str:
        return "get_place_details"

    @property
    def description(self) -> str:
        return (
            "Fetch details about a place by its Google Place ID. Use this when the user "
            "taps on a building in AR or asks about a specific location. Returns name, "
            "address, rating, review count, types, editorial summary, today's opening "
            "hours, price level and price range, website, phone number, accessibility "
            "info, amenity flags (good for children/groups, vegetarian, dogs, restroom), "
            "and top review snippets."
        )

    @property
    def parameters(self) -> dict:
        return {
            "type": "object",
            "properties": {
                "place_id": {
                    "type": "string",
                    "description": "Google Place ID of the location.",
                }
            },
            "required": ["place_id"],
        }

    async def execute(self, args: dict) -> dict:
        place_id: str = args.get("place_id", "")

        if not place_id:
            return {"error": "place_id is required"}

        if not _is_valid_place_id(place_id):
            log.TOOLS.warning(f"get_place_details → malformed place_id: {place_id!r}")
            return {"error": "invalid_place_id"}

        cache_key = f"place:{_PLACE_CACHE_VERSION}:{place_id}"
        lock_key = f"lock:{cache_key}"

        # 1. Cache check
        try:
            cached = await self._redis.get_cached(cache_key)
            if cached is not None:
                return cached
        except Exception as exc:
            log.CACHE.warning(f"Redis unavailable, skipping cache: {exc}")

        # 2. Stampede protection — try to acquire a short-lived lock. If another
        #    worker already holds it, wait briefly for them to populate the cache.
        acquired = False
        try:
            acquired = await self._redis.acquire_lock(lock_key, ttl_seconds=10)
            if not acquired:
                waited = await self._redis.wait_for_cache(cache_key, max_wait_s=2.0)
                if waited is not None:
                    return waited
                log.CACHE.info(f"lock held but cache empty after wait, fetching anyway: {cache_key}")
        except Exception as exc:
            log.CACHE.warning(f"Redis lock unavailable, proceeding unlocked: {exc}")

        try:
            result = await self._fetch_and_parse(place_id)
        finally:
            if acquired:
                try:
                    await self._redis.release_lock(lock_key)
                except Exception as exc:
                    log.CACHE.warning(f"Redis lock release failed: {exc}")

        # Don't cache error responses — they're transient.
        if "error" not in result:
            try:
                await self._redis.set_cached(cache_key, result, ttl_seconds=86400)
            except Exception as exc:
                log.CACHE.warning(f"Redis unavailable, skipping cache write: {exc}")

        return result

    async def _fetch_and_parse(self, place_id: str) -> dict:
        url = f"{_PLACES_BASE_URL}/{place_id}"
        headers = {
            "X-Goog-Api-Key": self._api_key,
            "X-Goog-FieldMask": _FIELD_MASK,
        }

        async with httpx.AsyncClient(timeout=10.0) as client:
            try:
                response = await client.get(url, headers=headers)
            except httpx.RequestError as exc:
                raise ExternalAPIError(f"Places API request failed: {exc}") from exc

        if response.status_code == 404:
            return {"error": "place_not_found"}

        if response.status_code >= 500:
            async with httpx.AsyncClient(timeout=10.0) as client:
                try:
                    response = await client.get(url, headers=headers)
                except httpx.RequestError as exc:
                    raise ExternalAPIError(f"Places API request failed on retry: {exc}") from exc
            if response.status_code >= 500:
                raise ExternalAPIError(
                    f"Places API returned {response.status_code}",
                    {"place_id": place_id, "status_code": response.status_code},
                )

        if response.status_code != 200:
            return {"error": f"places_api_error_{response.status_code}"}

        return _parse_place_response(response.json())


class SearchNearbyPlacesTool(Tool):
    def __init__(self, redis_client: RedisClient, api_key: str) -> None:
        self._redis = redis_client
        self._api_key = api_key

    @property
    def name(self) -> str:
        return "search_nearby_places"

    @property
    def description(self) -> str:
        return (
            "Search for places near the user's location. ALWAYS call this tool when the "
            "user asks for a recommendation, suggestion, or anything like 'what's nearby', "
            "'find me a cafe', 'where should I eat', 'somewhere cozy', etc. Do NOT guess "
            "or invent place names — use this tool to find real options. Supply a "
            "free-text query (e.g. 'cozy non-touristy cafe') OR an included_types list "
            "(e.g. ['cafe', 'bakery']). Returns a shortlist ranked by distance, each with "
            "place_id, name, primary_type_display, rating, user_rating_count, distance_m, "
            "open_now, and lat/lng. Follow up with get_place_details on the top 1-3 for "
            "richer info like reviews, hours, and contact details."
        )

    @property
    def parameters(self) -> dict:
        return {
            "type": "object",
            "properties": {
                "latitude": {
                    "type": "number",
                    "description": "Search center latitude. Defaults to user's current latitude if omitted.",
                },
                "longitude": {
                    "type": "number",
                    "description": "Search center longitude. Defaults to user's current longitude if omitted.",
                },
                "query": {
                    "type": "string",
                    "description": "Free-text query like 'vegetarian ramen' or 'quiet bookstore'. Omit for type-only search.",
                },
                "included_types": {
                    "type": "array",
                    "items": {"type": "string"},
                    "description": "Google Places types to filter by, e.g. ['restaurant'], ['cafe','bakery'], ['museum']. Max 50.",
                },
                "radius_m": {
                    "type": "integer",
                    "description": f"Search radius in meters. Default {_DEFAULT_SEARCH_RADIUS_M}, max {_MAX_SEARCH_RADIUS_M}.",
                },
                "max_results": {
                    "type": "integer",
                    "description": f"Number of results. Default {_DEFAULT_SEARCH_RESULTS}, max {_MAX_SEARCH_RESULTS}.",
                },
            },
        }

    async def execute(self, args: dict) -> dict:
        latitude = args.get("latitude")
        longitude = args.get("longitude")
        query = (args.get("query") or "").strip()
        included_types = args.get("included_types") or []
        radius_m = int(args.get("radius_m") or _DEFAULT_SEARCH_RADIUS_M)
        max_results = int(args.get("max_results") or _DEFAULT_SEARCH_RESULTS)

        if latitude is None or longitude is None:
            return {"error": "latitude_and_longitude_required"}

        if not query and not included_types:
            return {"error": "query_or_included_types_required"}

        radius_m = max(1, min(radius_m, _MAX_SEARCH_RADIUS_M))
        max_results = max(1, min(max_results, _MAX_SEARCH_RESULTS))

        cache_key = _nearby_cache_key(latitude, longitude, radius_m, query, included_types, max_results)

        try:
            cached = await self._redis.get_cached(cache_key)
            if cached is not None:
                return cached
        except Exception as exc:
            log.CACHE.warning(f"Redis unavailable, skipping cache: {exc}")

        if query:
            result = await self._search_text(latitude, longitude, query, radius_m, included_types, max_results)
        else:
            result = await self._search_nearby(latitude, longitude, radius_m, included_types, max_results)

        if "error" not in result:
            try:
                await self._redis.set_cached(cache_key, result, ttl_seconds=_NEARBY_CACHE_TTL_S)
            except Exception as exc:
                log.CACHE.warning(f"Redis unavailable, skipping cache write: {exc}")

        return result

    async def _search_nearby(
        self,
        latitude: float,
        longitude: float,
        radius_m: int,
        included_types: list[str],
        max_results: int,
    ) -> dict:
        body = {
            "maxResultCount": max_results,
            "locationRestriction": {
                "circle": {
                    "center": {"latitude": latitude, "longitude": longitude},
                    "radius": float(radius_m),
                }
            },
        }
        if included_types:
            body["includedTypes"] = included_types

        data = await self._post(_PLACES_SEARCH_NEARBY_URL, body)
        if isinstance(data, dict) and "error" in data:
            return data
        return _parse_search_response(data, latitude, longitude)

    async def _search_text(
        self,
        latitude: float,
        longitude: float,
        query: str,
        radius_m: int,
        included_types: list[str],
        max_results: int,
    ) -> dict:
        body: dict = {
            "textQuery": query,
            "maxResultCount": max_results,
            "locationBias": {
                "circle": {
                    "center": {"latitude": latitude, "longitude": longitude},
                    "radius": float(radius_m),
                }
            },
        }
        # searchText supports a single includedType, not a list — take the first.
        if included_types:
            body["includedType"] = included_types[0]

        data = await self._post(_PLACES_SEARCH_TEXT_URL, body)
        if isinstance(data, dict) and "error" in data:
            return data
        return _parse_search_response(data, latitude, longitude)

    async def _post(self, url: str, body: dict) -> dict:
        headers = {
            "X-Goog-Api-Key": self._api_key,
            "X-Goog-FieldMask": _SEARCH_FIELD_MASK,
            "Content-Type": "application/json",
        }

        async with httpx.AsyncClient(timeout=10.0) as client:
            try:
                response = await client.post(url, headers=headers, json=body)
            except httpx.RequestError as exc:
                raise ExternalAPIError(f"Places search request failed: {exc}") from exc

        if response.status_code >= 500:
            async with httpx.AsyncClient(timeout=10.0) as client:
                try:
                    response = await client.post(url, headers=headers, json=body)
                except httpx.RequestError as exc:
                    raise ExternalAPIError(f"Places search retry failed: {exc}") from exc
            if response.status_code >= 500:
                raise ExternalAPIError(
                    f"Places search returned {response.status_code}",
                    {"status_code": response.status_code},
                )

        if response.status_code != 200:
            log.TOOLS.warning(f"Places search non-200: {response.status_code} body={response.text[:200]}")
            return {"error": f"places_search_error_{response.status_code}"}

        return response.json()


def _nearby_cache_key(
    lat: float, lon: float, radius_m: int, query: str, included_types: list[str], max_results: int
) -> str:
    payload = {
        "lat": round(lat, 3),
        "lon": round(lon, 3),
        "r": radius_m,
        "q": query.lower(),
        "t": sorted(included_types),
        "n": max_results,
    }
    digest = hashlib.sha1(json.dumps(payload, sort_keys=True).encode("utf-8")).hexdigest()[:16]
    return f"nearby:{_NEARBY_CACHE_VERSION}:{digest}"


def _parse_search_response(data: dict, origin_lat: float, origin_lon: float) -> dict:
    raw_places = data.get("places", []) if isinstance(data, dict) else []
    results: list[dict] = []
    for p in raw_places:
        loc = p.get("location") or {}
        lat = loc.get("latitude")
        lon = loc.get("longitude")
        distance_m: int | None = None
        if lat is not None and lon is not None:
            distance_m = int(round(_haversine_m(origin_lat, origin_lon, lat, lon)))

        display_name = p.get("displayName") or {}
        primary_type_display = p.get("primaryTypeDisplayName") or {}
        current_hours = p.get("currentOpeningHours") or {}

        results.append({
            "place_id": p.get("id", ""),
            "name": display_name.get("text", ""),
            "address": p.get("formattedAddress", ""),
            "primary_type": p.get("primaryType"),
            "primary_type_display": primary_type_display.get("text"),
            "types": p.get("types", []),
            "rating": p.get("rating"),
            "user_rating_count": p.get("userRatingCount"),
            "price_level": p.get("priceLevel"),
            "open_now": current_hours.get("openNow"),
            "latitude": lat,
            "longitude": lon,
            "distance_m": distance_m,
        })

    # Sort by distance ascending when available; unknown distances pushed to the end.
    results.sort(key=lambda r: r["distance_m"] if r["distance_m"] is not None else 10**9)
    return {"results": results, "count": len(results)}


def _haversine_m(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6371000.0
    phi1 = math.radians(lat1)
    phi2 = math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dlambda = math.radians(lon2 - lon1)
    a = math.sin(dphi / 2) ** 2 + math.cos(phi1) * math.cos(phi2) * math.sin(dlambda / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


_VALID_PLACE_ID_RE = re.compile(r"^[A-Za-z0-9_\-]{5,}$")


def _is_valid_place_id(place_id: str) -> bool:
    return bool(_VALID_PLACE_ID_RE.match(place_id))


def _parse_place_response(data: dict) -> dict:
    name = data.get("displayName", {}).get("text", "")
    address = data.get("formattedAddress", "")
    rating = data.get("rating")
    user_rating_count = data.get("userRatingCount")
    types = data.get("types", [])
    primary_type = data.get("primaryType")
    primary_type_display = data.get("primaryTypeDisplayName", {}).get("text") if isinstance(
        data.get("primaryTypeDisplayName"), dict
    ) else None
    summary = data.get("editorialSummary", {}).get("text", "")
    price_level = data.get("priceLevel")
    price_range = _parse_price_range(data.get("priceRange"))
    location = data.get("location", {})
    latitude = location.get("latitude")
    longitude = location.get("longitude")

    # Prefer today's actual hours; fall back to regular weekly hours.
    current_hours_raw = data.get("currentOpeningHours")
    regular_hours_raw = data.get("regularOpeningHours")
    hours_source = current_hours_raw or regular_hours_raw
    opening_hours = format_opening_hours(hours_source) if hours_source else None
    open_now = hours_source.get("openNow") if isinstance(hours_source, dict) else None

    reviews = _parse_reviews(data.get("reviews", []))

    amenities = {
        "good_for_children": data.get("goodForChildren"),
        "good_for_groups": data.get("goodForGroups"),
        "serves_vegetarian_food": data.get("servesVegetarianFood"),
        "allows_dogs": data.get("allowsDogs"),
        "restroom": data.get("restroom"),
    }
    amenities = {k: v for k, v in amenities.items() if v is not None}

    return {
        "name": name,
        "address": address,
        "rating": rating,
        "user_rating_count": user_rating_count,
        "types": types,
        "primary_type": primary_type,
        "primary_type_display": primary_type_display,
        "summary": summary,
        "opening_hours": opening_hours,
        "open_now": open_now,
        "price_level": price_level,
        "price_range": price_range,
        "website_uri": data.get("websiteUri"),
        "phone_number": data.get("nationalPhoneNumber"),
        "accessibility": data.get("accessibilityOptions"),
        "amenities": amenities,
        "reviews": reviews,
        "latitude": latitude,
        "longitude": longitude,
    }


def _parse_price_range(price_range: dict | None) -> dict | None:
    if not isinstance(price_range, dict):
        return None
    start = price_range.get("startPrice", {})
    end = price_range.get("endPrice", {})
    return {
        "start_amount": start.get("units"),
        "end_amount": end.get("units"),
        "currency": start.get("currencyCode") or end.get("currencyCode"),
    }


def _parse_reviews(reviews: list[dict]) -> list[dict]:
    parsed: list[dict] = []
    for r in reviews[:3]:
        text_obj = r.get("text") or r.get("originalText") or {}
        text = text_obj.get("text") if isinstance(text_obj, dict) else None
        if not text:
            continue
        parsed.append({
            "rating": r.get("rating"),
            "text": text[:280],
            "relative_time": r.get("relativePublishTimeDescription"),
        })
    return parsed


def format_opening_hours(hours_dict: dict) -> str | None:
    try:
        now = datetime.now()
        weekday = now.weekday()  # Monday=0, Sunday=6
        # Places API uses Sunday=0 … Saturday=6
        api_day = (weekday + 1) % 7

        open_now: bool = hours_dict.get("openNow", False)
        periods: list[dict] = hours_dict.get("periods", [])

        # Find today's opening period
        for period in periods:
            open_info = period.get("open", {})
            close_info = period.get("close", {})
            if open_info.get("day") == api_day:
                open_hour = open_info.get("hour", 0)
                open_min = open_info.get("minute", 0)
                close_hour = close_info.get("hour", 0)
                close_min = close_info.get("minute", 0)
                open_str = f"{open_hour:02d}:{open_min:02d}"
                close_str = f"{close_hour:02d}:{close_min:02d}"
                status = "Open today" if open_now else "Opens today"
                return f"{status} {open_str} – {close_str}"

        if not open_now:
            # Find next open period
            for days_ahead in range(1, 8):
                next_day = (api_day + days_ahead) % 7
                for period in periods:
                    open_info = period.get("open", {})
                    if open_info.get("day") == next_day:
                        open_hour = open_info.get("hour", 0)
                        open_min = open_info.get("minute", 0)
                        label = "tomorrow" if days_ahead == 1 else f"in {days_ahead} days"
                        return f"Closed now, opens {label} at {open_hour:02d}:{open_min:02d}"

        return "Open now" if open_now else "Currently closed"
    except Exception:
        return None
