"""
Integration tests for BedrockSafetyReasoner.

Bedrock is mocked via unittest.mock — no real AWS calls are made.
"""
import json
from io import BytesIO
from unittest.mock import MagicMock, patch

import pytest

from app.models.safety import RouteEvaluation, SafetyAssessment
from services.safety.bedrock_reasoner import BedrockSafetyReasoner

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


def _make_bedrock_body(payload: dict) -> BytesIO:
    return BytesIO(json.dumps({"content": [{"type": "text", "text": json.dumps(payload)}]}).encode())


def _make_bedrock_text_body(text: str) -> BytesIO:
    return BytesIO(json.dumps({"content": [{"type": "text", "text": text}]}).encode())


def _make_reasoner() -> BedrockSafetyReasoner:
    with patch("services.safety.bedrock_reasoner.boto3.client"):
        reasoner = BedrockSafetyReasoner(region="us-east-1", model_id="anthropic.claude-3-sonnet-20240229-v1:0")
    return reasoner


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

class TestBedrockSafetyReasonerValidEvaluation:
    @pytest.mark.asyncio
    async def test_evaluate_returns_safety_assessment(self) -> None:
        reasoner = _make_reasoner()
        mock_response = MagicMock()
        mock_response["body"] = _make_bedrock_body(_VALID_BEDROCK_RESPONSE)
        reasoner._client.invoke_model.return_value = mock_response

        assessment = await reasoner.evaluate(_URBAN_EVALUATION)

        assert isinstance(assessment, SafetyAssessment)
        assert assessment.safety_score == 80
        assert assessment.confidence == 88
        assert "pedestrian" in assessment.reasoning.lower()
        assert len(assessment.risk_factors) > 0
        assert len(assessment.positive_factors) > 0

    @pytest.mark.asyncio
    async def test_evaluate_passes_route_context_to_bedrock(self) -> None:
        reasoner = _make_reasoner()
        mock_response = MagicMock()
        mock_response["body"] = _make_bedrock_body(_VALID_BEDROCK_RESPONSE)
        reasoner._client.invoke_model.return_value = mock_response

        await reasoner.evaluate(_URBAN_EVALUATION)

        call_kwargs = reasoner._client.invoke_model.call_args[1]
        body = json.loads(call_kwargs["body"])
        user_content = body["messages"][0]["content"]
        assert "route_urban_001" in user_content
        assert "urban" in user_content
        assert "2.34" in user_content  # 2340m → 2.34km

    @pytest.mark.asyncio
    async def test_evaluate_system_prompt_has_cache_control(self) -> None:
        reasoner = _make_reasoner()
        mock_response = MagicMock()
        mock_response["body"] = _make_bedrock_body(_VALID_BEDROCK_RESPONSE)
        reasoner._client.invoke_model.return_value = mock_response

        await reasoner.evaluate(_URBAN_EVALUATION)

        call_kwargs = reasoner._client.invoke_model.call_args[1]
        body = json.loads(call_kwargs["body"])
        system_block = body["system"][0]
        assert system_block["cache_control"] == {"type": "ephemeral"}

    @pytest.mark.asyncio
    async def test_evaluate_invalid_route_id_raises(self) -> None:
        reasoner = _make_reasoner()
        bad_eval = _URBAN_EVALUATION.model_copy(update={"route_id": ""})
        with pytest.raises(ValueError, match="route_id"):
            await reasoner.evaluate(bad_eval)


class TestBedrockSafetyReasonerMalformedJSON:
    @pytest.mark.asyncio
    async def test_malformed_json_returns_neutral_fallback(self) -> None:
        reasoner = _make_reasoner()
        mock_response = MagicMock()
        mock_response["body"] = _make_bedrock_text_body(_MALFORMED_BEDROCK_RESPONSE)
        reasoner._client.invoke_model.return_value = mock_response

        assessment = await reasoner.evaluate(_RURAL_EVALUATION)

        assert isinstance(assessment, SafetyAssessment)
        assert assessment.safety_score == 50
        assert assessment.confidence == 20
        assert "fallback" in assessment.reasoning.lower()

    @pytest.mark.asyncio
    async def test_missing_required_fields_returns_neutral_fallback(self) -> None:
        reasoner = _make_reasoner()
        incomplete = {"safety_score": 70}  # missing confidence, reasoning, etc.
        mock_response = MagicMock()
        mock_response["body"] = _make_bedrock_body(incomplete)
        reasoner._client.invoke_model.return_value = mock_response

        assessment = await reasoner.evaluate(_RURAL_EVALUATION)

        assert assessment.safety_score == 50
        assert assessment.confidence == 20

    @pytest.mark.asyncio
    async def test_markdown_fenced_json_is_parsed_correctly(self) -> None:
        reasoner = _make_reasoner()
        fenced = "```json\n" + json.dumps(_VALID_BEDROCK_RESPONSE) + "\n```"
        mock_response = MagicMock()
        mock_response["body"] = _make_bedrock_text_body(fenced)
        reasoner._client.invoke_model.return_value = mock_response

        assessment = await reasoner.evaluate(_URBAN_EVALUATION)

        assert assessment.safety_score == 80
        assert assessment.confidence == 88


class TestBedrockSafetyReasonerHealthCheck:
    @pytest.mark.asyncio
    async def test_health_check_returns_true_on_success(self) -> None:
        reasoner = _make_reasoner()
        mock_response = MagicMock()
        mock_response["body"] = _make_bedrock_text_body('{"status": "ok"}')
        reasoner._client.invoke_model.return_value = mock_response

        result = await reasoner.health_check()

        assert result is True

    @pytest.mark.asyncio
    async def test_health_check_returns_false_on_client_error(self) -> None:
        from botocore.exceptions import ClientError

        reasoner = _make_reasoner()
        reasoner._client.invoke_model.side_effect = ClientError(
            {"Error": {"Code": "ServiceUnavailableException", "Message": "Service down"}},
            "InvokeModel",
        )

        result = await reasoner.health_check()

        assert result is False

    @pytest.mark.asyncio
    async def test_health_check_returns_false_on_botocore_error(self) -> None:
        from botocore.exceptions import BotoCoreError

        reasoner = _make_reasoner()
        reasoner._client.invoke_model.side_effect = BotoCoreError()

        result = await reasoner.health_check()

        assert result is False

    @pytest.mark.asyncio
    async def test_health_check_does_not_raise(self) -> None:
        reasoner = _make_reasoner()
        reasoner._client.invoke_model.side_effect = Exception("Unexpected error")

        # Must never raise per ISafetyReasoner contract
        result = await reasoner.health_check()
        assert result is False
