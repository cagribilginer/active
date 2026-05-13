"""
Tests for the routes service layer and GetRouteSummaryTool.

Covers:
- Polyline decoding
- Cache key generation
- Route parsing from Google API response
- GetRouteSummaryTool integration with mocked HTTP + SafetyAgent
"""
from unittest.mock import AsyncMock, MagicMock, patch

import pytest

from app.services.routes_client import (
    _cache_key,
    _parse_duration,
    _parse_routes_response,
    decode_polyline,
    fetch_route_alternatives,
)
from app.services.route_navigation import get_safe_routes
from app.tools.routes import GetRouteSummaryTool


# ── Polyline decoding ────────────────────────────────────────────────────────


def test_decode_polyline_simple() -> None:
    # Encoding of [(38.5, -120.2), (40.7, -120.95), (43.252, -126.453)]
    encoded = "_p~iF~ps|U_ulLnnqC_mqNvxq`@"
    points = decode_polyline(encoded)
    assert len(points) == 3
    assert abs(points[0][0] - 38.5) < 0.001
    assert abs(points[0][1] - (-120.2)) < 0.001
    assert abs(points[1][0] - 40.7) < 0.001
    assert abs(points[2][0] - 43.252) < 0.001


def test_decode_polyline_empty() -> None:
    assert decode_polyline("") == []


def test_decode_polyline_single_point() -> None:
    # Encoding of a single point (0, 0) → "??"
    points = decode_polyline("??")
    assert len(points) == 1
    assert abs(points[0][0]) < 0.001
    assert abs(points[0][1]) < 0.001


# ── Duration parsing ─────────────────────────────────────────────────────────


def test_parse_duration_seconds() -> None:
    assert _parse_duration("1234s") == 1234


def test_parse_duration_no_suffix() -> None:
    assert _parse_duration("900") == 900


def test_parse_duration_invalid() -> None:
    assert _parse_duration("abc") == 0


# ── Cache key ────────────────────────────────────────────────────────────────


def test_cache_key_deterministic() -> None:
    key1 = _cache_key((41.008, 28.980), (41.013, 28.955), "walk")
    key2 = _cache_key((41.008, 28.980), (41.013, 28.955), "walk")
    assert key1 == key2


def test_cache_key_mode_differs() -> None:
    key_walk = _cache_key((41.008, 28.980), (41.013, 28.955), "walk")
    key_drive = _cache_key((41.008, 28.980), (41.013, 28.955), "drive")
    assert key_walk != key_drive


def test_cache_key_rounds_coordinates() -> None:
    key1 = _cache_key((41.00812, 28.98045), (41.01300, 28.95500), "walk")
    key2 = _cache_key((41.00849, 28.98001), (41.01300, 28.95500), "walk")
    assert key1 == key2


# ── Route response parsing ───────────────────────────────────────────────────


def test_parse_routes_response_basic() -> None:
    data = {
        "routes": [
            {
                "polyline": {"encodedPolyline": "_p~iF~ps|U_ulLnnqC_mqNvxq`@"},
                "duration": "900s",
                "distanceMeters": 1200,
                "routeLabels": ["DEFAULT_ROUTE"],
            },
            {
                "polyline": {"encodedPolyline": "_p~iF~ps|U_ulLnnqC_mqNvxq`@"},
                "duration": "1100s",
                "distanceMeters": 1500,
                "routeLabels": ["DEFAULT_ROUTE_ALTERNATE"],
            },
        ]
    }
    origin = (41.008, 28.980)
    destination = (41.013, 28.955)
    routes = _parse_routes_response(data, origin, destination)

    assert len(routes) == 2
    assert routes[0]["id"] == "route_0"
    assert routes[0]["distance_meters"] == 1200
    assert routes[0]["duration_seconds"] == 900
    assert routes[0]["encoded_polyline"] == "_p~iF~ps|U_ulLnnqC_mqNvxq`@"
    assert routes[0]["type"] == "urban"
    assert routes[0]["origin"] == [41.008, 28.980]
    assert routes[0]["destination"] == [41.013, 28.955]
    assert len(routes[0]["geometry"]) == 3


def test_parse_routes_response_skips_empty_polyline() -> None:
    data = {
        "routes": [
            {"polyline": {"encodedPolyline": ""}, "duration": "100s", "distanceMeters": 100},
            {"polyline": {"encodedPolyline": "_p~iF~ps|U_ulLnnqC_mqNvxq`@"}, "duration": "200s", "distanceMeters": 200},
        ]
    }
    routes = _parse_routes_response(data, (0, 0), (1, 1))
    assert len(routes) == 1
    assert routes[0]["distance_meters"] == 200


def test_parse_routes_response_empty() -> None:
    assert _parse_routes_response({}, (0, 0), (1, 1)) == []
    assert _parse_routes_response({"routes": []}, (0, 0), (1, 1)) == []


# ── fetch_route_alternatives (mocked HTTP) ───────────────────────────────────


@pytest.mark.asyncio
async def test_fetch_routes_no_api_key_returns_empty() -> None:
    from tests.conftest import FakeRedis
    redis = FakeRedis()
    routes = await fetch_route_alternatives(
        origin=(41.0, 28.9),
        destination=(41.1, 29.0),
        mode="walk",
        api_key="",
        redis=redis,
    )
    assert routes == []


@pytest.mark.asyncio
async def test_fetch_routes_uses_cache() -> None:
    from tests.conftest import FakeRedis
    redis = FakeRedis()

    cached_routes = [{"id": "route_0", "encoded_polyline": "abc", "distance_meters": 100, "duration_seconds": 60, "geometry": [[0, 0], [1, 1]], "origin": [0, 0], "destination": [1, 1], "type": "urban", "labels": []}]
    await redis.set_cached("route:v1:41.000,28.900:41.100,29.000:walk", {"routes": cached_routes})

    routes = await fetch_route_alternatives(
        origin=(41.0, 28.9),
        destination=(41.1, 29.0),
        mode="walk",
        api_key="test_key",
        redis=redis,
    )
    assert len(routes) == 1
    assert routes[0]["id"] == "route_0"


# ── get_safe_routes orchestration ────────────────────────────────────────────


@pytest.mark.asyncio
async def test_get_safe_routes_no_routes() -> None:
    from tests.conftest import FakeRedis, FakeSafetyAgent
    redis = FakeRedis()
    safety_agent = FakeSafetyAgent()

    result = await get_safe_routes(
        origin=(41.0, 28.9),
        destination=(41.1, 29.0),
        mode="walk",
        api_key="",
        redis=redis,
        safety_agent=safety_agent,
    )
    assert result["primary_route"] is None
    assert result["alternatives"] == []


@pytest.mark.asyncio
async def test_get_safe_routes_with_routes() -> None:
    from tests.conftest import FakeRedis, FakeSafetyAgent
    redis = FakeRedis()
    safety_agent = FakeSafetyAgent()

    cached_routes = [
        {"id": "route_0", "encoded_polyline": "abc123", "distance_meters": 1200, "duration_seconds": 900, "geometry": [[41.0, 28.9], [41.05, 28.95], [41.1, 29.0]], "origin": [41.0, 28.9], "destination": [41.1, 29.0], "type": "urban", "labels": []},
    ]
    await redis.set_cached("route:v1:41.000,28.900:41.100,29.000:walk", {"routes": cached_routes})

    result = await get_safe_routes(
        origin=(41.0, 28.9),
        destination=(41.1, 29.0),
        mode="walk",
        api_key="test_key",
        redis=redis,
        safety_agent=safety_agent,
    )
    assert result["primary_route"] is not None
    assert result["primary_route"]["safety_score"] == 75
    assert result["primary_route"]["encoded_polyline"] == "abc123"
    assert result["travel_mode"] == "walk"


# ── GetRouteSummaryTool ──────────────────────────────────────────────────────


@pytest.mark.asyncio
async def test_tool_missing_destination() -> None:
    from tests.conftest import FakeRedis, FakeSafetyAgent
    tool = GetRouteSummaryTool(FakeRedis(), "key", FakeSafetyAgent())
    result = await tool.execute({"origin_latitude": 41.0, "origin_longitude": 28.9})
    assert result["error"] == "destination_latitude and destination_longitude are required"


@pytest.mark.asyncio
async def test_tool_missing_origin() -> None:
    from tests.conftest import FakeRedis, FakeSafetyAgent
    tool = GetRouteSummaryTool(FakeRedis(), "key", FakeSafetyAgent())
    result = await tool.execute({"destination_latitude": 41.1, "destination_longitude": 29.0})
    assert result["error"] == "origin_latitude and origin_longitude are required"


@pytest.mark.asyncio
async def test_tool_returns_summary_text() -> None:
    from tests.conftest import FakeRedis, FakeSafetyAgent
    redis = FakeRedis()
    safety_agent = FakeSafetyAgent()

    cached_routes = [
        {"id": "route_0", "encoded_polyline": "xyz", "distance_meters": 2400, "duration_seconds": 1800, "geometry": [[41.0, 28.9], [41.1, 29.0]], "origin": [41.0, 28.9], "destination": [41.1, 29.0], "type": "urban", "labels": []},
    ]
    await redis.set_cached("route:v1:41.000,28.900:41.100,29.000:walk", {"routes": cached_routes})

    tool = GetRouteSummaryTool(redis, "test_key", safety_agent)
    result = await tool.execute({
        "origin_latitude": 41.0,
        "origin_longitude": 28.9,
        "destination_latitude": 41.1,
        "destination_longitude": 29.0,
        "mode": "walk",
    })

    assert "error" not in result
    assert result["primary_route"]["safety_score"] == 75
    assert "30 min walk" in result["summary_text"]
    assert "2.4 km" in result["summary_text"]
    assert "75/100" in result["summary_text"]


@pytest.mark.asyncio
async def test_tool_schema() -> None:
    from tests.conftest import FakeRedis, FakeSafetyAgent
    tool = GetRouteSummaryTool(FakeRedis(), "key", FakeSafetyAgent())
    schema = tool.to_tool_schema()
    assert schema["name"] == "get_route_summary"
    assert "destination_latitude" in schema["parameters"]["properties"]
    assert "destination_longitude" in schema["parameters"]["properties"]


# ── time_of_day plumbing ─────────────────────────────────────────────────────


class _SpySafetyAgent:
    """Captures the kwargs evaluate_route_safety is called with so we can
    assert the time_of_day plumbing from node → tool → service → agent stays
    intact (regression guard for the kwarg-mismatch bug that was masked by
    the FakeSafetyAgent stale signature)."""

    def __init__(self) -> None:
        self.last_time_of_day: str | None = "__sentinel__"

    async def check_current_location_safety(
        self, location: tuple, context: dict, time_of_day: str | None = None
    ) -> dict:
        return {"alert": False}

    async def evaluate_route_safety(
        self, routes: list[dict], time_of_day: str | None = None
    ) -> dict:
        self.last_time_of_day = time_of_day
        return {
            "primary_route": routes[0] if routes else {},
            "primary_assessment": {
                "safety_score": 80, "confidence": 90, "reasoning": "Test.",
                "risk_factors": [], "positive_factors": [],
            },
            "alternatives": [],
        }


@pytest.mark.asyncio
async def test_tool_forwards_time_of_day_to_safety_agent() -> None:
    from tests.conftest import FakeRedis
    redis = FakeRedis()
    spy = _SpySafetyAgent()

    cached_routes = [
        {"id": "route_0", "encoded_polyline": "xyz", "distance_meters": 2400,
         "duration_seconds": 1800, "geometry": [[41.0, 28.9], [41.1, 29.0]],
         "origin": [41.0, 28.9], "destination": [41.1, 29.0], "type": "urban", "labels": []},
    ]
    await redis.set_cached("route:v1:41.000,28.900:41.100,29.000:walk", {"routes": cached_routes})

    tool = GetRouteSummaryTool(redis, "test_key", spy)
    await tool.execute({
        "origin_latitude": 41.0,
        "origin_longitude": 28.9,
        "destination_latitude": 41.1,
        "destination_longitude": 29.0,
        "mode": "walk",
        # Internal kwarg injected by SafetyNode (prefixed _ so it isn't
        # exposed to the LLM via the tool's `parameters` schema).
        "_time_of_day": "23:45",
    })

    assert spy.last_time_of_day == "23:45"


@pytest.mark.asyncio
async def test_tool_omits_time_of_day_when_not_supplied() -> None:
    from tests.conftest import FakeRedis
    redis = FakeRedis()
    spy = _SpySafetyAgent()

    cached_routes = [
        {"id": "route_0", "encoded_polyline": "xyz", "distance_meters": 1000,
         "duration_seconds": 600, "geometry": [[41.0, 28.9], [41.1, 29.0]],
         "origin": [41.0, 28.9], "destination": [41.1, 29.0], "type": "urban", "labels": []},
    ]
    await redis.set_cached("route:v1:41.000,28.900:41.100,29.000:walk", {"routes": cached_routes})

    tool = GetRouteSummaryTool(redis, "test_key", spy)
    await tool.execute({
        "origin_latitude": 41.0,
        "origin_longitude": 28.9,
        "destination_latitude": 41.1,
        "destination_longitude": 29.0,
        "mode": "walk",
    })

    assert spy.last_time_of_day is None
