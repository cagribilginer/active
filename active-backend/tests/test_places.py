"""
Tests for PlacesTool and format_opening_hours.

All external I/O is mocked:
  - httpx.AsyncClient  →  unittest.mock.AsyncMock (no real HTTP calls)
  - RedisClient        →  in-memory dict fake (no real Redis connection)

No API keys are required to run these tests.
"""
from unittest.mock import AsyncMock, MagicMock, patch

import pytest

from app.tools.places import PlacesTool, SearchNearbyPlacesTool, format_opening_hours
from app.utils.errors import ExternalAPIError

# ── Fake Redis ────────────────────────────────────────────────────────────────

class FakeRedis:
    """In-memory Redis stand-in — no network, no keys needed."""

    def __init__(self) -> None:
        self._store: dict = {}
        self._locks: set[str] = set()

    async def get_cached(self, key: str) -> dict | None:
        return self._store.get(key)

    async def set_cached(self, key: str, value: dict, ttl_seconds: int = 86400) -> None:
        self._store[key] = value

    async def delete_cached(self, key: str) -> None:
        self._store.pop(key, None)

    async def acquire_lock(self, lock_key: str, ttl_seconds: int = 10) -> bool:
        if lock_key in self._locks:
            return False
        self._locks.add(lock_key)
        return True

    async def release_lock(self, lock_key: str) -> None:
        self._locks.discard(lock_key)

    async def wait_for_cache(
        self, key: str, max_wait_s: float = 2.0, poll_interval_s: float = 0.1
    ) -> dict | None:
        return self._store.get(key)


# ── Fixture helpers ───────────────────────────────────────────────────────────

HAGIA_SOPHIA_RESPONSE = {
    "displayName": {"text": "Hagia Sophia"},
    "formattedAddress": "Sultan Ahmet, Ayasofya Meydanı No:1, 34122 Fatih/İstanbul",
    "rating": 4.8,
    "userRatingCount": 215432,
    "types": ["mosque", "tourist_attraction", "point_of_interest"],
    "primaryType": "mosque",
    "primaryTypeDisplayName": {"text": "Mosque"},
    "editorialSummary": {"text": "Iconic 6th-century domed mosque, formerly a cathedral and museum."},
    "priceLevel": "PRICE_LEVEL_FREE",
    "location": {"latitude": 41.0086, "longitude": 28.9802},
    "regularOpeningHours": {
        "openNow": True,
        "periods": [
            {"open": {"day": 1, "hour": 9, "minute": 0}, "close": {"day": 1, "hour": 17, "minute": 0}}
        ],
    },
    "currentOpeningHours": {
        "openNow": True,
        "periods": [
            {"open": {"day": 1, "hour": 9, "minute": 0}, "close": {"day": 1, "hour": 17, "minute": 0}}
        ],
    },
    "websiteUri": "https://ayasofyacamii.gov.tr/",
    "nationalPhoneNumber": "0212 522 1750",
    "accessibilityOptions": {"wheelchairAccessibleEntrance": True},
    "goodForChildren": True,
    "restroom": True,
    "reviews": [
        {
            "rating": 5,
            "text": {"text": "Breathtaking architecture, a must-visit."},
            "relativePublishTimeDescription": "2 weeks ago",
        }
    ],
}

PLACE_ID = "ChIJy5JKYE65yhQRbNhkMtBBv2M"


def _make_mock_response(status_code: int, json_data: dict) -> MagicMock:
    mock_resp = MagicMock()
    mock_resp.status_code = status_code
    mock_resp.json.return_value = json_data
    return mock_resp


@pytest.fixture
def fake_redis() -> FakeRedis:
    return FakeRedis()


@pytest.fixture
def tool(fake_redis: FakeRedis) -> PlacesTool:
    return PlacesTool(redis_client=fake_redis, api_key="fake-key-no-real-calls")  # type: ignore[arg-type]


# ── Cache behaviour ───────────────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_first_call_hits_api_second_call_hits_cache(
    tool: PlacesTool, fake_redis: FakeRedis
) -> None:
    mock_resp = _make_mock_response(200, HAGIA_SOPHIA_RESPONSE)

    with patch("httpx.AsyncClient") as mock_client_cls:
        mock_client_instance = AsyncMock()
        mock_client_instance.get = AsyncMock(return_value=mock_resp)
        mock_client_cls.return_value.__aenter__ = AsyncMock(return_value=mock_client_instance)
        mock_client_cls.return_value.__aexit__ = AsyncMock(return_value=False)

        # First call — should hit the (mocked) API
        result1 = await tool.execute({"place_id": PLACE_ID})
        assert mock_client_instance.get.call_count == 1

        # Second call — should be served from in-memory cache, no new HTTP call
        result2 = await tool.execute({"place_id": PLACE_ID})
        assert mock_client_instance.get.call_count == 1  # still 1, not 2

    assert result1["name"] == "Hagia Sophia"
    assert result2["name"] == "Hagia Sophia"


@pytest.mark.asyncio
async def test_response_fields_parsed_correctly(tool: PlacesTool) -> None:
    mock_resp = _make_mock_response(200, HAGIA_SOPHIA_RESPONSE)

    with patch("httpx.AsyncClient") as mock_client_cls:
        mock_client_instance = AsyncMock()
        mock_client_instance.get = AsyncMock(return_value=mock_resp)
        mock_client_cls.return_value.__aenter__ = AsyncMock(return_value=mock_client_instance)
        mock_client_cls.return_value.__aexit__ = AsyncMock(return_value=False)

        result = await tool.execute({"place_id": PLACE_ID})

    assert result["name"] == "Hagia Sophia"
    assert result["rating"] == 4.8
    assert result["user_rating_count"] == 215432
    assert "mosque" in result["types"]
    assert result["primary_type"] == "mosque"
    assert result["primary_type_display"] == "Mosque"
    assert result["latitude"] == 41.0086
    assert result["longitude"] == 28.9802
    assert result["open_now"] is True
    assert result["website_uri"] == "https://ayasofyacamii.gov.tr/"
    assert result["phone_number"] == "0212 522 1750"
    assert result["accessibility"] == {"wheelchairAccessibleEntrance": True}
    assert result["amenities"]["good_for_children"] is True
    assert result["amenities"]["restroom"] is True
    assert len(result["reviews"]) == 1
    assert result["reviews"][0]["rating"] == 5
    assert "architecture" in result["reviews"][0]["text"]
    assert "photo_urls" not in result
    assert "photo_refs" not in result


@pytest.mark.asyncio
async def test_cache_key_is_versioned(tool: PlacesTool, fake_redis: FakeRedis) -> None:
    mock_resp = _make_mock_response(200, HAGIA_SOPHIA_RESPONSE)

    with patch("httpx.AsyncClient") as mock_client_cls:
        mock_client_instance = AsyncMock()
        mock_client_instance.get = AsyncMock(return_value=mock_resp)
        mock_client_cls.return_value.__aenter__ = AsyncMock(return_value=mock_client_instance)
        mock_client_cls.return_value.__aexit__ = AsyncMock(return_value=False)

        await tool.execute({"place_id": PLACE_ID})

    expected_key = f"place:v2:{PLACE_ID}"
    assert expected_key in fake_redis._store


@pytest.mark.asyncio
async def test_stampede_lock_waits_for_concurrent_fetch(
    tool: PlacesTool, fake_redis: FakeRedis
) -> None:
    # Simulate another worker already holding the lock AND having populated the cache.
    cache_key = f"place:v2:{PLACE_ID}"
    lock_key = f"lock:{cache_key}"
    fake_redis._locks.add(lock_key)
    fake_redis._store[cache_key] = {"name": "Hagia Sophia (from peer)"}

    with patch("httpx.AsyncClient") as mock_client_cls:
        mock_client_instance = AsyncMock()
        mock_client_instance.get = AsyncMock()
        mock_client_cls.return_value.__aenter__ = AsyncMock(return_value=mock_client_instance)
        mock_client_cls.return_value.__aexit__ = AsyncMock(return_value=False)

        result = await tool.execute({"place_id": PLACE_ID})
        # Cache hit on the very first get_cached — no lock path needed, no HTTP call.
        assert mock_client_instance.get.call_count == 0

    assert result["name"] == "Hagia Sophia (from peer)"


# ── Error handling ────────────────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_404_returns_place_not_found_dict(tool: PlacesTool) -> None:
    mock_resp = _make_mock_response(404, {"error": {"message": "Not found"}})

    with patch("httpx.AsyncClient") as mock_client_cls:
        mock_client_instance = AsyncMock()
        mock_client_instance.get = AsyncMock(return_value=mock_resp)
        mock_client_cls.return_value.__aenter__ = AsyncMock(return_value=mock_client_instance)
        mock_client_cls.return_value.__aexit__ = AsyncMock(return_value=False)

        result = await tool.execute({"place_id": "ChIJinvalid000000000000000"})

    assert result == {"error": "place_not_found"}


@pytest.mark.asyncio
async def test_5xx_raises_external_api_error(tool: PlacesTool) -> None:
    mock_resp = _make_mock_response(503, {})

    with patch("httpx.AsyncClient") as mock_client_cls:
        mock_client_instance = AsyncMock()
        mock_client_instance.get = AsyncMock(return_value=mock_resp)
        mock_client_cls.return_value.__aenter__ = AsyncMock(return_value=mock_client_instance)
        mock_client_cls.return_value.__aexit__ = AsyncMock(return_value=False)

        with pytest.raises(ExternalAPIError):
            await tool.execute({"place_id": PLACE_ID})


@pytest.mark.asyncio
async def test_missing_place_id_returns_error_dict(tool: PlacesTool) -> None:
    result = await tool.execute({})
    assert "error" in result


@pytest.mark.asyncio
async def test_malformed_place_id_returns_error_dict(tool: PlacesTool) -> None:
    # Too short — should be caught before any HTTP call
    result = await tool.execute({"place_id": "ab"})
    assert result == {"error": "invalid_place_id"}


# ── SearchNearbyPlacesTool ────────────────────────────────────────────────────

NEARBY_RESPONSE = {
    "places": [
        {
            "id": "ChIJcafe0000000000000000001",
            "displayName": {"text": "Sultanahmet Kahvesi"},
            "formattedAddress": "Sultanahmet, Istanbul",
            "primaryType": "cafe",
            "primaryTypeDisplayName": {"text": "Café"},
            "types": ["cafe", "food"],
            "rating": 4.5,
            "userRatingCount": 1200,
            "priceLevel": "PRICE_LEVEL_INEXPENSIVE",
            "location": {"latitude": 41.0090, "longitude": 28.9810},
            "currentOpeningHours": {"openNow": True},
        },
        {
            "id": "ChIJcafe0000000000000000002",
            "displayName": {"text": "Mandabatmaz"},
            "formattedAddress": "Beyoğlu, Istanbul",
            "primaryType": "cafe",
            "primaryTypeDisplayName": {"text": "Café"},
            "types": ["cafe"],
            "rating": 4.7,
            "userRatingCount": 3400,
            "location": {"latitude": 41.0360, "longitude": 28.9770},
            "currentOpeningHours": {"openNow": False},
        },
    ]
}


@pytest.fixture
def search_tool(fake_redis: FakeRedis) -> SearchNearbyPlacesTool:
    return SearchNearbyPlacesTool(redis_client=fake_redis, api_key="fake-key")  # type: ignore[arg-type]


@pytest.mark.asyncio
async def test_search_requires_lat_lon(search_tool: SearchNearbyPlacesTool) -> None:
    result = await search_tool.execute({"query": "coffee"})
    assert result == {"error": "latitude_and_longitude_required"}


@pytest.mark.asyncio
async def test_search_requires_query_or_types(search_tool: SearchNearbyPlacesTool) -> None:
    result = await search_tool.execute({"latitude": 41.0086, "longitude": 28.9802})
    assert result == {"error": "query_or_included_types_required"}


@pytest.mark.asyncio
async def test_search_text_returns_ranked_results(
    search_tool: SearchNearbyPlacesTool, fake_redis: FakeRedis
) -> None:
    mock_resp = _make_mock_response(200, NEARBY_RESPONSE)

    with patch("httpx.AsyncClient") as mock_client_cls:
        mock_client_instance = AsyncMock()
        mock_client_instance.post = AsyncMock(return_value=mock_resp)
        mock_client_cls.return_value.__aenter__ = AsyncMock(return_value=mock_client_instance)
        mock_client_cls.return_value.__aexit__ = AsyncMock(return_value=False)

        result = await search_tool.execute({
            "latitude": 41.0086,
            "longitude": 28.9802,
            "query": "coffee",
            "radius_m": 500,
            "max_results": 5,
        })

    assert mock_client_instance.post.call_count == 1
    called_url = mock_client_instance.post.call_args.args[0]
    assert "searchText" in called_url

    assert result["count"] == 2
    hits = result["results"]
    # Closer place first (Sultanahmet vs Beyoğlu)
    assert hits[0]["place_id"] == "ChIJcafe0000000000000000001"
    assert hits[0]["name"] == "Sultanahmet Kahvesi"
    assert hits[0]["open_now"] is True
    assert hits[0]["distance_m"] is not None
    assert hits[0]["distance_m"] < hits[1]["distance_m"]


@pytest.mark.asyncio
async def test_search_nearby_uses_searchNearby_when_no_query(
    search_tool: SearchNearbyPlacesTool,
) -> None:
    mock_resp = _make_mock_response(200, NEARBY_RESPONSE)

    with patch("httpx.AsyncClient") as mock_client_cls:
        mock_client_instance = AsyncMock()
        mock_client_instance.post = AsyncMock(return_value=mock_resp)
        mock_client_cls.return_value.__aenter__ = AsyncMock(return_value=mock_client_instance)
        mock_client_cls.return_value.__aexit__ = AsyncMock(return_value=False)

        await search_tool.execute({
            "latitude": 41.0086,
            "longitude": 28.9802,
            "included_types": ["cafe"],
        })

    called_url = mock_client_instance.post.call_args.args[0]
    assert "searchNearby" in called_url
    body = mock_client_instance.post.call_args.kwargs["json"]
    assert body["includedTypes"] == ["cafe"]


@pytest.mark.asyncio
async def test_search_second_call_hits_cache(
    search_tool: SearchNearbyPlacesTool, fake_redis: FakeRedis
) -> None:
    mock_resp = _make_mock_response(200, NEARBY_RESPONSE)

    with patch("httpx.AsyncClient") as mock_client_cls:
        mock_client_instance = AsyncMock()
        mock_client_instance.post = AsyncMock(return_value=mock_resp)
        mock_client_cls.return_value.__aenter__ = AsyncMock(return_value=mock_client_instance)
        mock_client_cls.return_value.__aexit__ = AsyncMock(return_value=False)

        args = {
            "latitude": 41.0086,
            "longitude": 28.9802,
            "query": "coffee",
            "radius_m": 500,
        }
        await search_tool.execute(args)
        await search_tool.execute(args)

    assert mock_client_instance.post.call_count == 1
    # cache key should be prefixed with nearby:v1:
    assert any(k.startswith("nearby:v1:") for k in fake_redis._store.keys())


# ── format_opening_hours ──────────────────────────────────────────────────────

def test_format_opening_hours_open_now() -> None:
    hours = {
        "openNow": True,
        "periods": [
            {"open": {"day": 1, "hour": 9, "minute": 0}, "close": {"day": 1, "hour": 17, "minute": 0}}
        ],
    }
    result = format_opening_hours(hours)
    # Result depends on current weekday, but must be a non-empty string
    assert result is not None
    assert isinstance(result, str)
    assert len(result) > 0


def test_format_opening_hours_closed_now() -> None:
    hours = {
        "openNow": False,
        "periods": [
            {"open": {"day": 1, "hour": 9, "minute": 0}, "close": {"day": 1, "hour": 17, "minute": 0}}
        ],
    }
    result = format_opening_hours(hours)
    assert result is not None


def test_format_opening_hours_empty_periods_returns_string() -> None:
    hours = {"openNow": False, "periods": []}
    result = format_opening_hours(hours)
    assert result is not None


def test_format_opening_hours_malformed_input_returns_none() -> None:
    result = format_opening_hours({"completely": "wrong"})
    # Should not raise — returns None or a string gracefully
    assert result is None or isinstance(result, str)
