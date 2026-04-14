import re
from datetime import datetime

import httpx

from app.services.redis_client import RedisClient
from app.tools.base import Tool
from app.utils import logging as log
from app.utils.errors import ExternalAPIError

_PLACES_BASE_URL = "https://places.googleapis.com/v1/places"
_FIELD_MASK = (
    "displayName,formattedAddress,rating,types,editorialSummary,"
    "regularOpeningHours,priceLevel,location,photos"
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
            "address, rating, types, editorial summary, opening hours, and price level."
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

        cache_key = f"place:{place_id}"

        # 1. Cache check
        try:
            cached = await self._redis.get_cached(cache_key)
            if cached is not None:
                return cached
        except Exception as exc:
            log.CACHE.warning(f"Redis unavailable, skipping cache: {exc}")

        # 2. Call Places API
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
            # Retry once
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

        data = response.json()
        result = _parse_place_response(data)

        # 3. Cache result
        try:
            await self._redis.set_cached(cache_key, result, ttl_seconds=86400)
        except Exception as exc:
            log.CACHE.warning(f"Redis unavailable, skipping cache write: {exc}")

        return result


_VALID_PLACE_ID_RE = re.compile(r"^[A-Za-z0-9_\-]{5,}$")


def _is_valid_place_id(place_id: str) -> bool:
    return bool(_VALID_PLACE_ID_RE.match(place_id))


def _parse_place_response(data: dict) -> dict:
    name = data.get("displayName", {}).get("text", "")
    address = data.get("formattedAddress", "")
    rating = data.get("rating")
    types = data.get("types", [])
    summary = data.get("editorialSummary", {}).get("text", "")
    price_level = data.get("priceLevel")
    location = data.get("location", {})
    latitude = location.get("latitude")
    longitude = location.get("longitude")

    opening_hours_raw = data.get("regularOpeningHours")
    opening_hours = format_opening_hours(opening_hours_raw) if opening_hours_raw else None

    photos = data.get("photos", [])
    photo_urls = [
        f"https://places.googleapis.com/v1/{p['name']}/media?maxHeightPx=800&key=REDACTED"
        for p in photos
        if "name" in p
    ]

    return {
        "name": name,
        "address": address,
        "rating": rating,
        "types": types,
        "summary": summary,
        "opening_hours": opening_hours,
        "price_level": price_level,
        "latitude": latitude,
        "longitude": longitude,
        "photo_urls": photo_urls,
    }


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
