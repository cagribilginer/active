"""
Tests for the safety monitor endpoints and integrated services.

Covers:
- POST /v1/monitor/check-location
- POST /v1/monitor/evaluate-routes
- BedrockSafetyReasoner (mocked BedrockClient)
- SafetyAgent (formerly MonitorAgent) service logic
"""
import json
from collections.abc import AsyncGenerator
from contextlib import asynccontextmanager
from unittest.mock import AsyncMock, MagicMock, patch

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.api.v1.monitor_routes import router as monitor_router
from app.models.safety import RouteEvaluation, SafetyAssessment
from app.services.safety.bedrock_reasoner import BedrockSafetyReasoner
from app.services.safety.safety_agent import SafetyAgent
from app.utils.errors import register_exception_handlers


# ── Fixtures ─────────────────────────────────────────────────────────────────


class FakeBedrockClientForSafety:
    """Minimal BedrockClient stub that returns controllable JSON responses."""

    def __init__(self, response: str = "") -> None:
        self._response = response

    async def generate_json(
        self,
        system_prompt: str,
        user_message: str,
        model_tier: str = "fast",
    ) -> str:
        return self._response


def _safe_response_json() -> str:
    return json.dumps({
        "safety_score": 82,
        "confidence": 90,
        "reasoning": "Well-lit urban route with good pedestrian infrastructure.",
        "risk_factors": ["Minor traffic crossings"],
        "positive_factors": ["Urban environment", "Short distance", "Daytime"],
    })


def _dangerous_response_json() -> str:
    return json.dumps({
        "safety_score": 25,
        "confidence": 85,
        "reasoning": "Remote nighttime route with no mobile signal and rough terrain.",
        "risk_factors": ["Nighttime", "No signal", "Isolation", "Rough terrain"],
        "positive_factors": ["Established path"],
    })


def _medium_risk_response_json() -> str:
    return json.dumps({
        "safety_score": 42,
        "confidence": 75,
        "reasoning": "Dimly lit suburban route with moderate isolation after dark.",
        "risk_factors": ["Low lighting", "Sparse pedestrians"],
        "positive_factors": ["Paved road", "Moderate distance"],
    })


@pytest.fixture
def safe_reasoner() -> BedrockSafetyReasoner:
    client = FakeBedrockClientForSafety(_safe_response_json())
    return BedrockSafetyReasoner(bedrock_client=client)  # type: ignore[arg-type]


@pytest.fixture
def dangerous_reasoner() -> BedrockSafetyReasoner:
    client = FakeBedrockClientForSafety(_dangerous_response_json())
    return BedrockSafetyReasoner(bedrock_client=client)  # type: ignore[arg-type]


@pytest.fixture
def medium_risk_reasoner() -> BedrockSafetyReasoner:
    client = FakeBedrockClientForSafety(_medium_risk_response_json())
    return BedrockSafetyReasoner(bedrock_client=client)  # type: ignore[arg-type]


@pytest.fixture
def monitor_client_safe(safe_reasoner: BedrockSafetyReasoner) -> TestClient:
    """TestClient with a SafetyAgent backed by a safe-scoring reasoner."""
    monitor_agent = SafetyAgent(safety_reasoner=safe_reasoner)

    @asynccontextmanager
    async def lifespan(app: FastAPI) -> AsyncGenerator[None, None]:
        app.state.safety_agent = monitor_agent
        yield

    test_app = FastAPI(lifespan=lifespan)
    register_exception_handlers(test_app)
    test_app.include_router(monitor_router, prefix="/v1")

    with TestClient(test_app) as c:
        return c


@pytest.fixture
def monitor_client_dangerous(dangerous_reasoner: BedrockSafetyReasoner) -> TestClient:
    """TestClient with a SafetyAgent backed by a dangerous-scoring reasoner."""
    monitor_agent = SafetyAgent(safety_reasoner=dangerous_reasoner)

    @asynccontextmanager
    async def lifespan(app: FastAPI) -> AsyncGenerator[None, None]:
        app.state.safety_agent = monitor_agent
        yield

    test_app = FastAPI(lifespan=lifespan)
    register_exception_handlers(test_app)
    test_app.include_router(monitor_router, prefix="/v1")

    with TestClient(test_app) as c:
        return c


# ── BedrockSafetyReasoner unit tests ─────────────────────────────────────────


@pytest.mark.asyncio
async def test_reasoner_returns_valid_assessment(safe_reasoner: BedrockSafetyReasoner) -> None:
    evaluation = RouteEvaluation(
        route_id="route_test_1",
        origin=(41.0082, 28.9784),
        destination=(41.0136, 28.9550),
        route_geometry=[(41.0082, 28.9784), (41.0136, 28.9550)],
        distance_meters=2340,
        duration_seconds=1800,
        route_type="urban",
    )
    result = await safe_reasoner.evaluate(evaluation)

    assert result.safety_score == 82
    assert result.confidence == 90
    assert "urban" in result.reasoning.lower() or "well-lit" in result.reasoning.lower()
    assert len(result.risk_factors) > 0
    assert len(result.positive_factors) > 0


@pytest.mark.asyncio
async def test_reasoner_rejects_empty_route_id(safe_reasoner: BedrockSafetyReasoner) -> None:
    evaluation = RouteEvaluation(
        route_id="",
        origin=(41.0, 28.9),
        destination=(41.1, 29.0),
        route_geometry=[(41.0, 28.9), (41.1, 29.0)],
        distance_meters=1000,
        duration_seconds=600,
    )
    with pytest.raises(ValueError, match="route_id must not be empty"):
        await safe_reasoner.evaluate(evaluation)


@pytest.mark.asyncio
async def test_reasoner_rejects_negative_distance(safe_reasoner: BedrockSafetyReasoner) -> None:
    evaluation = RouteEvaluation(
        route_id="r1",
        origin=(41.0, 28.9),
        destination=(41.1, 29.0),
        route_geometry=[(41.0, 28.9), (41.1, 29.0)],
        distance_meters=-100,
        duration_seconds=600,
    )
    with pytest.raises(ValueError, match="distance_meters must be non-negative"):
        await safe_reasoner.evaluate(evaluation)


@pytest.mark.asyncio
async def test_reasoner_rejects_negative_duration(safe_reasoner: BedrockSafetyReasoner) -> None:
    evaluation = RouteEvaluation(
        route_id="r1",
        origin=(41.0, 28.9),
        destination=(41.1, 29.0),
        route_geometry=[(41.0, 28.9), (41.1, 29.0)],
        distance_meters=1000,
        duration_seconds=-1,
    )
    with pytest.raises(ValueError, match="duration_seconds must be non-negative"):
        await safe_reasoner.evaluate(evaluation)


@pytest.mark.asyncio
async def test_reasoner_handles_malformed_json() -> None:
    """When LLM returns garbage, reasoner should return neutral assessment."""
    client = FakeBedrockClientForSafety("this is not json at all")
    reasoner = BedrockSafetyReasoner(bedrock_client=client)  # type: ignore[arg-type]

    evaluation = RouteEvaluation(
        route_id="r1",
        origin=(41.0, 28.9),
        destination=(41.1, 29.0),
        route_geometry=[(41.0, 28.9), (41.1, 29.0)],
        distance_meters=1000,
        duration_seconds=600,
    )
    result = await reasoner.evaluate(evaluation)

    assert result.safety_score == 50
    assert result.confidence == 20
    assert "unavailable" in result.reasoning.lower()


@pytest.mark.asyncio
async def test_reasoner_handles_json_with_markdown_fences() -> None:
    """LLM sometimes wraps JSON in ```json ... ``` — reasoner should strip them."""
    wrapped = '```json\n' + _safe_response_json() + '\n```'
    client = FakeBedrockClientForSafety(wrapped)
    reasoner = BedrockSafetyReasoner(bedrock_client=client)  # type: ignore[arg-type]

    evaluation = RouteEvaluation(
        route_id="r1",
        origin=(41.0, 28.9),
        destination=(41.1, 29.0),
        route_geometry=[(41.0, 28.9), (41.1, 29.0)],
        distance_meters=1000,
        duration_seconds=600,
    )
    result = await reasoner.evaluate(evaluation)

    assert result.safety_score == 82


@pytest.mark.asyncio
async def test_reasoner_handles_missing_optional_fields() -> None:
    """If LLM omits risk/positive factors, reasoner should still parse."""
    minimal = json.dumps({
        "safety_score": 70,
        "confidence": 60,
        "reasoning": "Moderate route.",
    })
    client = FakeBedrockClientForSafety(minimal)
    reasoner = BedrockSafetyReasoner(bedrock_client=client)  # type: ignore[arg-type]

    evaluation = RouteEvaluation(
        route_id="r1",
        origin=(41.0, 28.9),
        destination=(41.1, 29.0),
        route_geometry=[(41.0, 28.9), (41.1, 29.0)],
        distance_meters=1000,
        duration_seconds=600,
    )
    result = await reasoner.evaluate(evaluation)

    assert result.safety_score == 70
    assert result.risk_factors == []
    assert result.positive_factors == []


@pytest.mark.asyncio
async def test_reasoner_health_check_passes() -> None:
    client = FakeBedrockClientForSafety('{"status": "ok"}')
    reasoner = BedrockSafetyReasoner(bedrock_client=client)  # type: ignore[arg-type]
    assert await reasoner.health_check() is True


@pytest.mark.asyncio
async def test_reasoner_health_check_fails_gracefully() -> None:
    client = MagicMock()
    client.generate_json = AsyncMock(side_effect=RuntimeError("connection refused"))
    reasoner = BedrockSafetyReasoner(bedrock_client=client)  # type: ignore[arg-type]
    assert await reasoner.health_check() is False


# ── SafetyAgent unit tests ──────────────────────────────────────────────────


@pytest.mark.asyncio
async def test_monitor_agent_check_location_safe(safe_reasoner: BedrockSafetyReasoner) -> None:
    agent = SafetyAgent(safety_reasoner=safe_reasoner)
    result = await agent.check_current_location_safety(
        location=(41.0082, 28.9784),
        context={"route_type": "urban"},
    )
    assert result["alert"] is False


@pytest.mark.asyncio
async def test_monitor_agent_check_location_high_severity(dangerous_reasoner: BedrockSafetyReasoner) -> None:
    agent = SafetyAgent(safety_reasoner=dangerous_reasoner)
    result = await agent.check_current_location_safety(
        location=(41.0082, 28.9784),
        context={"route_type": "rural"},
    )
    assert result["alert"] is True
    assert result["severity"] == "high"
    assert result["safety_score"] == 25
    assert result["message"] != ""


@pytest.mark.asyncio
async def test_monitor_agent_check_location_medium_severity(medium_risk_reasoner: BedrockSafetyReasoner) -> None:
    agent = SafetyAgent(safety_reasoner=medium_risk_reasoner)
    result = await agent.check_current_location_safety(
        location=(41.0082, 28.9784),
        context={"route_type": "suburban"},
    )
    assert result["alert"] is True
    assert result["severity"] == "medium"
    assert result["safety_score"] == 42


@pytest.mark.asyncio
async def test_monitor_agent_evaluate_routes_returns_safest_primary(safe_reasoner: BedrockSafetyReasoner) -> None:
    agent = SafetyAgent(safety_reasoner=safe_reasoner)
    routes = [
        {
            "id": "route_a",
            "origin": [41.0082, 28.9784],
            "destination": [41.0136, 28.9550],
            "geometry": [[41.0082, 28.9784], [41.0136, 28.9550]],
            "distance_meters": 2000,
            "duration_seconds": 1500,
            "type": "urban",
        },
        {
            "id": "route_b",
            "origin": [41.0082, 28.9784],
            "destination": [41.0200, 28.9400],
            "geometry": [[41.0082, 28.9784], [41.0200, 28.9400]],
            "distance_meters": 4000,
            "duration_seconds": 3000,
            "type": "suburban",
        },
    ]
    result = await agent.evaluate_route_safety(routes)

    assert "primary_route" in result
    assert "primary_assessment" in result
    assert "alternatives" in result
    assert result["primary_assessment"]["safety_score"] == 82


@pytest.mark.asyncio
async def test_monitor_agent_evaluate_routes_sorts_by_score() -> None:
    """When routes have different scores, primary should be the highest."""
    call_count = 0

    class AlternatingClient:
        async def generate_json(self, system_prompt: str, user_message: str, model_tier: str = "fast") -> str:
            nonlocal call_count
            call_count += 1
            if call_count == 1:
                return json.dumps({"safety_score": 40, "confidence": 80, "reasoning": "Risky route."})
            return json.dumps({"safety_score": 90, "confidence": 85, "reasoning": "Very safe route."})

    reasoner = BedrockSafetyReasoner(bedrock_client=AlternatingClient())  # type: ignore[arg-type]
    agent = SafetyAgent(safety_reasoner=reasoner)

    routes = [
        {
            "id": "risky_route",
            "origin": [41.0, 28.9],
            "destination": [41.1, 29.0],
            "geometry": [[41.0, 28.9], [41.1, 29.0]],
            "distance_meters": 5000,
            "duration_seconds": 3600,
            "type": "rural",
        },
        {
            "id": "safe_route",
            "origin": [41.0, 28.9],
            "destination": [41.05, 28.95],
            "geometry": [[41.0, 28.9], [41.05, 28.95]],
            "distance_meters": 1000,
            "duration_seconds": 600,
            "type": "urban",
        },
    ]
    result = await agent.evaluate_route_safety(routes)

    assert result["primary_route"]["id"] == "safe_route"
    assert result["primary_assessment"]["safety_score"] == 90
    assert len(result["alternatives"]) == 1
    assert result["alternatives"][0]["assessment"]["safety_score"] == 40


# ── Route endpoint integration tests ─────────────────────────────────────────


def test_check_location_safe_returns_no_alert(monitor_client_safe: TestClient) -> None:
    response = monitor_client_safe.post(
        "/v1/monitor/check-location",
        json={"location": [41.0082, 28.9784], "context": {"route_type": "urban"}},
    )
    assert response.status_code == 200
    data = response.json()
    assert data["alert"] is False


def test_check_location_dangerous_returns_alert(monitor_client_dangerous: TestClient) -> None:
    response = monitor_client_dangerous.post(
        "/v1/monitor/check-location",
        json={"location": [41.0082, 28.9784], "context": {"route_type": "rural"}},
    )
    assert response.status_code == 200
    data = response.json()
    assert data["alert"] is True
    assert data["severity"] == "high"
    assert data["safety_score"] == 25
    assert "message" in data


def test_check_location_missing_location_returns_422(monitor_client_safe: TestClient) -> None:
    response = monitor_client_safe.post(
        "/v1/monitor/check-location",
        json={"context": {"route_type": "urban"}},
    )
    assert response.status_code == 422


def test_check_location_empty_context_ok(monitor_client_safe: TestClient) -> None:
    response = monitor_client_safe.post(
        "/v1/monitor/check-location",
        json={"location": [41.0082, 28.9784]},
    )
    assert response.status_code == 200
    assert response.json()["alert"] is False


def test_evaluate_routes_returns_primary_and_alternatives(monitor_client_safe: TestClient) -> None:
    routes = [
        {
            "id": "route_1",
            "origin": [41.0082, 28.9784],
            "destination": [41.0136, 28.9550],
            "geometry": [[41.0082, 28.9784], [41.0136, 28.9550]],
            "distance_meters": 2340,
            "duration_seconds": 1800,
            "type": "urban",
        },
        {
            "id": "route_2",
            "origin": [41.0082, 28.9784],
            "destination": [41.0200, 28.9400],
            "geometry": [[41.0082, 28.9784], [41.0200, 28.9400]],
            "distance_meters": 4000,
            "duration_seconds": 3000,
            "type": "suburban",
        },
    ]
    response = monitor_client_safe.post(
        "/v1/monitor/evaluate-routes",
        json={"routes": routes},
    )
    assert response.status_code == 200
    data = response.json()
    assert "primary_route" in data
    assert "primary_assessment" in data
    assert "alternatives" in data
    assert data["primary_assessment"]["safety_score"] == 82


def test_evaluate_routes_empty_list_returns_422(monitor_client_safe: TestClient) -> None:
    response = monitor_client_safe.post(
        "/v1/monitor/evaluate-routes",
        json={"routes": []},
    )
    assert response.status_code == 422


def test_evaluate_routes_missing_routes_field_returns_422(monitor_client_safe: TestClient) -> None:
    response = monitor_client_safe.post(
        "/v1/monitor/evaluate-routes",
        json={},
    )
    assert response.status_code == 422


def test_evaluate_routes_single_route_no_alternatives(monitor_client_safe: TestClient) -> None:
    routes = [
        {
            "id": "only_route",
            "origin": [41.0, 28.9],
            "destination": [41.1, 29.0],
            "geometry": [[41.0, 28.9], [41.1, 29.0]],
            "distance_meters": 3000,
            "duration_seconds": 2000,
            "type": "mixed",
        },
    ]
    response = monitor_client_safe.post(
        "/v1/monitor/evaluate-routes",
        json={"routes": routes},
    )
    assert response.status_code == 200
    data = response.json()
    assert data["primary_route"]["id"] == "only_route"
    assert data["alternatives"] == []


# ── Pipeline non-interference test ───────────────────────────────────────────


def test_main_pipeline_unaffected_by_monitor_routes(
    client: TestClient,
    hagia_sophia_packet_dict: dict,
) -> None:
    """The existing /v1/process endpoint still works after monitor routes are added."""
    response = client.post("/v1/process", json=hagia_sophia_packet_dict)
    assert response.status_code == 200
    data = response.json()
    assert data["mode"] == "informational"
    assert data["reply_text"] != ""
