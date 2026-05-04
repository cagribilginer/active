import httpx

from app.config import get_settings
from app.utils import logging as log

_GEOCODE_URL = "https://maps.googleapis.com/maps/api/geocode/json"
_TIMEOUT = 3.0


async def reverse_geocode(latitude: float, longitude: float) -> str:
    """Return a human-readable location string for the given coordinates.

    Uses Google Geocoding API with the same API key as Places.
    Returns a concise description like "Sarıyer, Istanbul, Turkey" or
    falls back to raw coordinates on failure.
    """
    api_key = get_settings().GOOGLE_PLACES_API_KEY
    if not api_key:
        return f"{latitude}, {longitude}"

    try:
        async with httpx.AsyncClient(timeout=_TIMEOUT) as client:
            resp = await client.get(
                _GEOCODE_URL,
                params={
                    "latlng": f"{latitude},{longitude}",
                    "key": api_key,
                    "result_type": "neighborhood|sublocality|locality",
                    "language": "en",
                },
            )
            resp.raise_for_status()
            data = resp.json()

        results = data.get("results", [])
        if not results:
            # Retry without result_type filter
            async with httpx.AsyncClient(timeout=_TIMEOUT) as client:
                resp = await client.get(
                    _GEOCODE_URL,
                    params={
                        "latlng": f"{latitude},{longitude}",
                        "key": api_key,
                        "language": "en",
                    },
                )
                resp.raise_for_status()
                data = resp.json()
            results = data.get("results", [])

        if not results:
            return f"{latitude}, {longitude}"

        # Pick the most useful result — prefer neighborhood/sublocality level
        best = results[0].get("formatted_address", f"{latitude}, {longitude}")
        for r in results:
            types = r.get("types", [])
            if any(t in types for t in ("neighborhood", "sublocality", "sublocality_level_1")):
                best = r.get("formatted_address", best)
                break

        log.TOOLS.debug(f"Reverse geocode ({latitude}, {longitude}) → {best}")
        return best

    except Exception as exc:
        log.TOOLS.warning(f"Reverse geocode failed: {exc}")
        return f"{latitude}, {longitude}"
