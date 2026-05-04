"""
Integration tests for BedrockSafetyReasoner.

The shared BedrockClient.generate_json is mocked — no real AWS calls are made.
Tests verify the reasoner correctly formats prompts, parses responses, and
handles edge cases (malformed JSON, missing fields, markdown fences).
"""
import json
from unittest.mock import AsyncMock, MagicMock

import pytest

from app.models.safety import RouteEvaluation, SafetyAssessment
from app.services.safety.bedrock_reasoner import BedrockSafetyReasoner

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

_URBAN_EVALUATION = RouteEvaluation(
    route_id="route_urban_001",
    origin=(41.0082, 28.9784),
    destination=(41.0136, 28.9550),
    route_geometry=[(41.0082, 28.9784), (41.0100, 28.9700), (41.0136, 28.9550)],
    distance_meters=2340,
    duration_seconds=1800,
    route_type="urban",
    terrain_types=["sidewalk", "pedestrian_zone"],
)

_RURAL_EVALUATION = RouteEvaluation(
    route_id="route_rural_001",
    origin=(40.1200, 29.0500),
    destination=(40.2500, 29.2000),
    route_geometry=[(40.1200, 29.0500), (40.1800, 29.1200), (40.2500, 29.2000)],
    distance_meters=18000,
    duration_seconds=14400,
    route_type="rural",
    terrain_types=["dirt_path", "uneven"],
)

_VALID_BEDROCK_RESPONSE = {
    "safety_score": 80,
    "confidence": 88,
    "reasoning": "Short urban route through a pedestrian zone with good infrastructure. Flat terrain and sidewalks reduce physical risk. Emergency services are nearby.",
    "risk_factors": ["Minor traffic crossings"],
    "positive_factors": ["Urban environment", "Sidewalks present", "Short distance"],
}

_MALFORMED_BEDROCK_RESPONSE = "Sorry, I cannot assess this route right now. Please try again."


def _make_reasoner(response: str = "") -> BedrockSafetyReasoner:
    """Create a reasoner with a mocked BedrockClient."""
    client = MagicMock()
    client.generate_json = AsyncMock(return_value=response)
    return BedrockSafetyReasoner(bedrock_client=client)


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

class TestBedrockSafetyReasonerValidEvaluation:
    @pytest.mark.asyncio
    async def test_evaluate_returns_safety_assessment(self) -> None:
        reasoner = _make_reasoner(json.dumps(_VALID_BEDROCK_RESPONSE))

        assessment = await reasoner.evaluate(_URBAN_EVALUATION)

        assert isinstance(assessment, SafetyAssessment)
        assert assessment.safety_score == 80
        assert assessment.confidence == 88
        assert "pedestrian" in assessment.reasoning.lower()
        assert len(assessment.risk_factors) > 0
        assert len(assessment.positive_factors) > 0

    @pytest.mark.asyncio
    async def test_evaluate_passes_route_context_to_bedrock(self) -> None:
        reasoner = _make_reasoner(json.dumps(_VALID_BEDROCK_RESPONSE))

        await reasoner.evaluate(_URBAN_EVALUATION)

        call_kwargs = reasoner._client.generate_json.call_args[1]
        user_msg = call_kwargs["user_message"]
        assert "route_urban_001" in user_msg
        assert "urban" in user_msg
        assert "2.34" in user_msg  # 2340m → 2.34km

    @pytest.mark.asyncio
    async def test_evaluate_uses_fast_model_tier(self) -> None:
        reasoner = _make_reasoner(json.dumps(_VALID_BEDROCK_RESPONSE))

        await reasoner.evaluate(_URBAN_EVALUATION)

        call_kwargs = reasoner._client.generate_json.call_args[1]
        assert call_kwargs["model_tier"] == "fast"

    @pytest.mark.asyncio
    async def test_evaluate_sends_system_prompt(self) -> None:
        reasoner = _make_reasoner(json.dumps(_VALID_BEDROCK_RESPONSE))

        await reasoner.evaluate(_URBAN_EVALUATION)

        call_kwargs = reasoner._client.generate_json.call_args[1]
        system = call_kwargs["system_prompt"]
        assert "solo travel safety advisor" in system.lower()
        assert "SCORING GUIDE" in system

    @pytest.mark.asyncio
    async def test_evaluate_invalid_route_id_raises(self) -> None:
        reasoner = _make_reasoner(json.dumps(_VALID_BEDROCK_RESPONSE))
        bad_eval = _URBAN_EVALUATION.model_copy(update={"route_id": ""})
        with pytest.raises(ValueError, match="route_id"):
            await reasoner.evaluate(bad_eval)

    @pytest.mark.asyncio
    async def test_evaluate_negative_distance_raises(self) -> None:
        reasoner = _make_reasoner(json.dumps(_VALID_BEDROCK_RESPONSE))
        bad_eval = _URBAN_EVALUATION.model_copy(update={"distance_meters": -1})
        with pytest.raises(ValueError, match="distance_meters"):
            await reasoner.evaluate(bad_eval)

    @pytest.mark.asyncio
    async def test_evaluate_negative_duration_raises(self) -> None:
        reasoner = _make_reasoner(json.dumps(_VALID_BEDROCK_RESPONSE))
        bad_eval = _URBAN_EVALUATION.model_copy(update={"duration_seconds": -1})
        with pytest.raises(ValueError, match="duration_seconds"):
            await reasoner.evaluate(bad_eval)


class TestBedrockSafetyReasonerMalformedJSON:
    @pytest.mark.asyncio
    async def test_malformed_json_returns_neutral_fallback(self) -> None:
        reasoner = _make_reasoner(_MALFORMED_BEDROCK_RESPONSE)

        assessment = await reasoner.evaluate(_RURAL_EVALUATION)

        assert isinstance(assessment, SafetyAssessment)
        assert assessment.safety_score == 50
        assert assessment.confidence == 20
        assert "fallback" in assessment.reasoning.lower() or "unavailable" in assessment.reasoning.lower()

    @pytest.mark.asyncio
    async def test_missing_required_fields_returns_neutral_fallback(self) -> None:
        incomplete = {"safety_score": 70}  # missing confidence, reasoning
        reasoner = _make_reasoner(json.dumps(incomplete))

        assessment = await reasoner.evaluate(_RURAL_EVALUATION)

        assert assessment.safety_score == 50
        assert assessment.confidence == 20

    @pytest.mark.asyncio
    async def test_markdown_fenced_json_is_parsed_correctly(self) -> None:
        fenced = "```json\n" + json.dumps(_VALID_BEDROCK_RESPONSE) + "\n```"
        reasoner = _make_reasoner(fenced)

        assessment = await reasoner.evaluate(_URBAN_EVALUATION)

        assert assessment.safety_score == 80
        assert assessment.confidence == 88

    @pytest.mark.asyncio
    async def test_plain_markdown_fence_without_language_tag(self) -> None:
        fenced = "```\n" + json.dumps(_VALID_BEDROCK_RESPONSE) + "\n```"
        reasoner = _make_reasoner(fenced)

        assessment = await reasoner.evaluate(_URBAN_EVALUATION)

        assert assessment.safety_score == 80

    @pytest.mark.asyncio
    async def test_empty_response_returns_neutral_fallback(self) -> None:
        reasoner = _make_reasoner("")

        assessment = await reasoner.evaluate(_RURAL_EVALUATION)

        assert assessment.safety_score == 50
        assert assessment.confidence == 20


class TestBedrockSafetyReasonerHealthCheck:
    @pytest.mark.asyncio
    async def test_health_check_returns_true_on_success(self) -> None:
        reasoner = _make_reasoner('{"status": "ok"}')

        result = await reasoner.health_check()

        assert result is True

    @pytest.mark.asyncio
    async def test_health_check_returns_false_on_error(self) -> None:
        client = MagicMock()
        client.generate_json = AsyncMock(side_effect=RuntimeError("connection refused"))
        reasoner = BedrockSafetyReasoner(bedrock_client=client)

        result = await reasoner.health_check()

        assert result is False

    @pytest.mark.asyncio
    async def test_health_check_does_not_raise(self) -> None:
        client = MagicMock()
        client.generate_json = AsyncMock(side_effect=Exception("Unexpected"))
        reasoner = BedrockSafetyReasoner(bedrock_client=client)

        result = await reasoner.health_check()

        assert result is False
