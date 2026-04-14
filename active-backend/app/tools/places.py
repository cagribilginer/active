import re
from datetime import datetime

import httpx

from app.services.redis_client import RedisClient
from app.tools.base import Tool
from app.utils import logging as log
from app.utils.errors import ExternalAPIError

_PLACES_BASE_URL = "https://places.googleapis.com/v1/places"
_PLACE_CACHE_VERSION = "v2"
_FIELD_MASK = (
    "displayName,formattedAddress,rating,userRatingCount,types,primaryType,"
    "primaryTypeDisplayName,editorialSummary,regularOpeningHours,"
    "currentOpeningHours,priceLevel,priceRange,location,photos,reviews,"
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
            "top review snippets, and photo URLs."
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

    photos = data.get("photos", [])
    photo_refs = [p["name"] for p in photos if "name" in p]
    photo_urls = [
        f"https://places.googleapis.com/v1/{ref}/media?maxHeightPx=800&key=REDACTED"
        for ref in photo_refs
    ]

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
        "photo_refs": photo_refs,
        "photo_urls": photo_urls,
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
