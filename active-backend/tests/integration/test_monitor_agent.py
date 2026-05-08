"""
Integration tests for SafetyAgent (formerly MonitorAgent).

SafetyReasoner is mocked — no real Bedrock calls are made.
"""
import pytest
from unittest.mock import AsyncMock

from app.models.safety import RouteEvaluation, SafetyAssessment
from app.services.safety_interface import ISafetyReasoner
from app.services.safety.safety_agent import SafetyAgent

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def _make_assessment(safety_score: int, reasoning: str = "Test assessment") -> SafetyAssessment:
    return SafetyAssessment(
        safety_score=safety_score,
        confidence=85,
        reasoning=reasoning,
        risk_factors=[],
        positive_factors=[],
    )


def _make_route(route_id: str, route_type: str = "urban") -> dict:
    return {
        "id": route_id,
        "origin": [41.0082, 28.9784],
        "destination": [41.0136, 28.9550],
        "geometry": [[41.0082, 28.9784], [41.0100, 28.9700], [41.0136, 28.9550]],
        "distance_meters": 2340,
        "duration_seconds": 1800,
        "type": route_type,
        "terrain_types": ["sidewalk"],
    }


# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------

@pytest.fixture
def mock_safety_reasoner() -> AsyncMock:
    reasoner = AsyncMock(spec=ISafetyReasoner)
    reasoner.evaluate = AsyncMock(
        return_value=_make_assessment(75)
    )
    return reasoner


@pytest.fixture
def agent(mock_safety_reasoner: AsyncMock) -> SafetyAgent:
    return SafetyAgent(safety_reasoner=mock_safety_reasoner)


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

@pytest.mark.asyncio
async def test_evaluate_route_safety_returns_safest(mock_safety_reasoner: AsyncMock) -> None:
    """Primary route must be the one with the highest safety score."""
    scores = [45, 80, 62]
    mock_safety_reasoner.evaluate = AsyncMock(
        side_effect=[_make_assessment(s) for s in scores]
    )
    agent = SafetyAgent(safety_reasoner=mock_safety_reasoner)

    routes = [_make_route(f"route_{i+1}") for i in range(3)]
    result = await agent.evaluate_route_safety(routes)

    assert result["primary_route"]["id"] == "route_2"
    assert result["primary_assessment"]["safety_score"] == 80

    alternative_scores = [a["assessment"]["safety_score"] for a in result["alternatives"]]
    assert alternative_scores == sorted(alternative_scores, reverse=True)
    assert 45 in alternative_scores
    assert 62 in alternative_scores


@pytest.mark.asyncio
async def test_check_current_location_safety_triggers_alert(mock_safety_reasoner: AsyncMock) -> None:
    """A location with safety_score=25 (< 30) must produce alert=True with severity='high'."""
    mock_safety_reasoner.evaluate = AsyncMock(
        return_value=_make_assessment(25, reasoning="Isolated area with poor lighting")
    )
    agent = SafetyAgent(safety_reasoner=mock_safety_reasoner)

    result = await agent.check_current_location_safety(
        location=(41.0082, 28.9784),
        context={"route_type": "urban", "terrain_types": ["sidewalk"]},
    )

    assert result["alert"] is True
    assert result["severity"] == "high"
    assert result["safety_score"] == 25
    assert result["message"]


@pytest.mark.asyncio
async def test_check_current_location_safety_medium_severity(mock_safety_reasoner: AsyncMock) -> None:
    """A location with safety_score between 30 and 49 must produce severity='medium'."""
    mock_safety_reasoner.evaluate = AsyncMock(
        return_value=_make_assessment(42, reasoning="Moderate risk area")
    )
    agent = SafetyAgent(safety_reasoner=mock_safety_reasoner)

    result = await agent.check_current_location_safety(
        location=(41.0082, 28.9784),
        context={"route_type": "suburban", "terrain_types": []},
    )

    assert result["alert"] is True
    assert result["severity"] == "medium"
    assert result["safety_score"] == 42


@pytest.mark.asyncio
async def test_check_current_location_safety_no_alert(mock_safety_reasoner: AsyncMock) -> None:
    """A location with safety_score=75 must produce alert=False with no extra keys."""
    mock_safety_reasoner.evaluate = AsyncMock(
        return_value=_make_assessment(75)
    )
    agent = SafetyAgent(safety_reasoner=mock_safety_reasoner)

    result = await agent.check_current_location_safety(
        location=(41.0082, 28.9784),
        context={"route_type": "urban", "terrain_types": ["sidewalk"]},
    )

    assert result == {"alert": False}


@pytest.mark.asyncio
async def test_monitor_agent_handles_empty_routes(agent: SafetyAgent) -> None:
    """An empty routes list must raise an error (IndexError from sort result access)."""
    with pytest.raises((IndexError, RuntimeError)):
        await agent.evaluate_route_safety([])


@pytest.mark.asyncio
async def test_evaluate_route_safety_single_route(mock_safety_reasoner: AsyncMock) -> None:
    """A single route must be returned as primary with an empty alternatives list."""
    mock_safety_reasoner.evaluate = AsyncMock(return_value=_make_assessment(70))
    agent = SafetyAgent(safety_reasoner=mock_safety_reasoner)

    result = await agent.evaluate_route_safety([_make_route("only_route")])

    assert result["primary_route"]["id"] == "only_route"
    assert result["primary_assessment"]["safety_score"] == 70
    assert result["alternatives"] == []


@pytest.mark.asyncio
async def test_evaluate_route_safety_two_routes_one_alternative(mock_safety_reasoner: AsyncMock) -> None:
    """Two routes must yield one alternative, not two."""
    mock_safety_reasoner.evaluate = AsyncMock(
        side_effect=[_make_assessment(60), _make_assessment(40)]
    )
    agent = SafetyAgent(safety_reasoner=mock_safety_reasoner)

    routes = [_make_route("r1"), _make_route("r2")]
    result = await agent.evaluate_route_safety(routes)

    assert result["primary_assessment"]["safety_score"] == 60
    assert len(result["alternatives"]) == 1
    assert result["alternatives"][0]["assessment"]["safety_score"] == 40


@pytest.mark.asyncio
async def test_check_current_location_safety_boundary_score_50(mock_safety_reasoner: AsyncMock) -> None:
    """A location with safety_score=50 (exactly at threshold) must produce alert=False."""
    mock_safety_reasoner.evaluate = AsyncMock(return_value=_make_assessment(50))
    agent = SafetyAgent(safety_reasoner=mock_safety_reasoner)

    result = await agent.check_current_location_safety(
        location=(41.0082, 28.9784),
        context={"route_type": "urban", "terrain_types": []},
    )

    assert result == {"alert": False}


@pytest.mark.asyncio
async def test_check_current_location_safety_boundary_score_49(mock_safety_reasoner: AsyncMock) -> None:
    """A location with safety_score=49 (just below threshold) must produce alert=True, severity=medium."""
    mock_safety_reasoner.evaluate = AsyncMock(return_value=_make_assessment(49))
    agent = SafetyAgent(safety_reasoner=mock_safety_reasoner)

    result = await agent.check_current_location_safety(
        location=(41.0082, 28.9784),
        context={"route_type": "urban", "terrain_types": []},
    )

    assert result["alert"] is True
    assert result["severity"] == "medium"


@pytest.mark.asyncio
async def test_check_current_location_uses_context_defaults(mock_safety_reasoner: AsyncMock) -> None:
    """Empty context must not raise — defaults to route_type=mixed, terrain_types=[]."""
    mock_safety_reasoner.evaluate = AsyncMock(return_value=_make_assessment(75))
    agent = SafetyAgent(safety_reasoner=mock_safety_reasoner)

    result = await agent.check_current_location_safety(
        location=(41.0082, 28.9784),
        context={},
    )

    assert result == {"alert": False}
    call_arg: RouteEvaluation = mock_safety_reasoner.evaluate.call_args[0][0]
    assert call_arg.route_type == "mixed"
    assert call_arg.terrain_types == []
