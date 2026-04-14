"""
Tests for PlacesTool and format_opening_hours.

All external I/O is mocked:
  - httpx.AsyncClient  →  unittest.mock.AsyncMock (no real HTTP calls)
  - RedisClient        →  in-memory dict fake (no real Redis connection)

No API keys are required to run these tests.
"""
from unittest.mock import AsyncMock, MagicMock, patch

import pytest

from app.tools.places import PlacesTool, format_opening_hours
from app.utils.errors import ExternalAPIError

# ── Fake Redis ────────────────────────────────────────────────────────────────

class FakeRedis:
    """In-memory Redis stand-in — no network, no keys needed."""

    def __init__(self) -> None:
        self._store: dict = {}

    async def get_cached(self, key: str) -> dict | None:
        return self._store.get(key)

    async def set_cached(self, key: str, value: dict, ttl_seconds: int = 86400) -> None:
        self._store[key] = value

    async def delete_cached(self, key: str) -> None:
        self._store.pop(key, None)


# ── Fixture helpers ───────────────────────────────────────────────────────────

HAGIA_SOPHIA_RESPONSE = {
    "displayName": {"text": "Hagia Sophia"},
    "formattedAddress": "Sultan Ahmet, Ayasofya Meydanı No:1, 34122 Fatih/İstanbul",
    "rating": 4.8,
    "types": ["mosque", "tourist_attraction", "point_of_interest"],
    "editorialSummary": {"text": "Iconic 6th-century domed mosque, formerly a cathedral and museum."},
    "priceLevel": "PRICE_LEVEL_FREE",
    "location": {"latitude": 41.0086, "longitude": 28.9802},
    "regularOpeningHours": {
        "openNow": True,
        "periods": [
            {"open": {"day": 1, "hour": 9, "minute": 0}, "close": {"day": 1, "hour": 17, "minute": 0}}
        ],
    },
    "photos": [
        {"name": "places/ChIJy5JKYE65yhQRbNhkMtBBv2M/photos/photo1"}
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
    assert "mosque" in result["types"]
    assert result["latitude"] == 41.0086
    assert result["longitude"] == 28.9802
    assert isinstance(result["photo_urls"], list)
    assert len(result["photo_urls"]) == 1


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
