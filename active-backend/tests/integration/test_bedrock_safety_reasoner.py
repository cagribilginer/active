"""
Integration tests for BedrockSafetyReasoner.

_call_bedrock is mocked at the async boundary — no real AWS calls or
asyncio.to_thread wrapping is exercised. Tests for _call_bedrock itself
(payload construction, cache_control) mock asyncio.to_thread directly.
"""
import asyncio
import json
from unittest.mock import AsyncMock, MagicMock, patch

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


def _make_reasoner() -> BedrockSafetyReasoner:
    with patch("services.safety.bedrock_reasoner.boto3.client"):
        reasoner = BedrockSafetyReasoner(region="us-east-1", model_id="anthropic.claude-3-sonnet-20240229-v1:0")
    return reasoner


def _stub_call_bedrock(reasoner: BedrockSafetyReasoner, return_text: str) -> None:
    """Replace _call_bedrock with an AsyncMock returning pre-built text."""
    reasoner._call_bedrock = AsyncMock(return_value=return_text)


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

class TestBedrockSafetyReasonerValidEvaluation:
    @pytest.mark.asyncio
    async def test_evaluate_returns_safety_assessment(self) -> None:
        reasoner = _make_reasoner()
        _stub_call_bedrock(reasoner, json.dumps(_VALID_BEDROCK_RESPONSE))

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
        _stub_call_bedrock(reasoner, json.dumps(_VALID_BEDROCK_RESPONSE))

        await reasoner.evaluate(_URBAN_EVALUATION)

        _, user_content = reasoner._call_bedrock.call_args[0]
        assert "route_urban_001" in user_content
        assert "urban" in user_content
        assert "2.34" in user_content  # 2340m → 2.34km

    @pytest.mark.asyncio
    async def test_evaluate_system_prompt_has_cache_control(self) -> None:
        """cache_control is embedded in the body JSON built by _call_bedrock.
        Verify by intercepting the body kwarg passed to invoke_model."""
        reasoner = _make_reasoner()
        captured: list[str] = []

        def fake_invoke(**kwargs: object) -> dict:
            captured.append(kwargs["body"])  # type: ignore[arg-type]
            from io import BytesIO
            payload = json.dumps({"content": [{"type": "text", "text": json.dumps(_VALID_BEDROCK_RESPONSE)}]})
            return {"body": BytesIO(payload.encode())}

        reasoner._client.invoke_model.side_effect = fake_invoke
        with patch("asyncio.to_thread", new=lambda fn, **kw: _sync_to_coro(fn, **kw)):
            await reasoner.evaluate(_URBAN_EVALUATION)

        body = json.loads(captured[0])
        system_block = body["system"][0]
        assert system_block["cache_control"] == {"type": "ephemeral"}

    @pytest.mark.asyncio
    async def test_evaluate_invalid_route_id_raises(self) -> None:
        reasoner = _make_reasoner()
        bad_eval = _URBAN_EVALUATION.model_copy(update={"route_id": ""})
        with pytest.raises(ValueError, match="route_id"):
            await reasoner.evaluate(bad_eval)

    @pytest.mark.asyncio
    async def test_evaluate_negative_distance_raises(self) -> None:
        reasoner = _make_reasoner()
        bad_eval = _URBAN_EVALUATION.model_copy(update={"distance_meters": -1})
        with pytest.raises(ValueError, match="distance_meters"):
            await reasoner.evaluate(bad_eval)

    @pytest.mark.asyncio
    async def test_evaluate_negative_duration_raises(self) -> None:
        reasoner = _make_reasoner()
        bad_eval = _URBAN_EVALUATION.model_copy(update={"duration_seconds": -1})
        with pytest.raises(ValueError, match="duration_seconds"):
            await reasoner.evaluate(bad_eval)


async def _sync_to_coro(fn, **kwargs):  # type: ignore[no-untyped-def]
    """Run a sync callable as a coroutine (replaces asyncio.to_thread in tests)."""
    return fn(**kwargs)


class TestBedrockCallBedrock:
    """Exercise _call_bedrock payload construction using asyncio.to_thread bypass."""

    @pytest.mark.asyncio
    async def test_call_bedrock_builds_correct_body(self) -> None:
        from io import BytesIO
        reasoner = _make_reasoner()
        captured: list[str] = []

        def fake_invoke(**kwargs: object) -> dict:
            captured.append(kwargs["body"])  # type: ignore[arg-type]
            payload = json.dumps({"content": [{"type": "text", "text": "hello"}]})
            return {"body": BytesIO(payload.encode())}

        reasoner._client.invoke_model.side_effect = fake_invoke
        with patch("asyncio.to_thread", new=lambda fn, **kw: _sync_to_coro(fn, **kw)):
            text = await reasoner._call_bedrock("sys", "user msg")

        assert text == "hello"
        body = json.loads(captured[0])
        assert body["messages"][0]["role"] == "user"
        assert body["messages"][0]["content"] == "user msg"
        assert body["system"][0]["cache_control"] == {"type": "ephemeral"}

    @pytest.mark.asyncio
    async def test_call_bedrock_raises_runtime_on_client_error(self) -> None:
        from botocore.exceptions import ClientError

        reasoner = _make_reasoner()
        reasoner._client.invoke_model.side_effect = ClientError(
            {"Error": {"Code": "AccessDeniedException", "Message": "denied"}},
            "InvokeModel",
        )
        with patch("asyncio.to_thread", new=lambda fn, **kw: _sync_to_coro(fn, **kw)):
            with pytest.raises(RuntimeError, match="Bedrock API error"):
                await reasoner._call_bedrock("sys", "msg")

    @pytest.mark.asyncio
    async def test_call_bedrock_raises_runtime_on_botocore_error(self) -> None:
        from botocore.exceptions import BotoCoreError

        reasoner = _make_reasoner()
        reasoner._client.invoke_model.side_effect = BotoCoreError()
        with patch("asyncio.to_thread", new=lambda fn, **kw: _sync_to_coro(fn, **kw)):
            with pytest.raises(RuntimeError, match="connectivity"):
                await reasoner._call_bedrock("sys", "msg")


class TestBedrockSafetyReasonerMalformedJSON:
    @pytest.mark.asyncio
    async def test_malformed_json_returns_neutral_fallback(self) -> None:
        reasoner = _make_reasoner()
        _stub_call_bedrock(reasoner, _MALFORMED_BEDROCK_RESPONSE)

        assessment = await reasoner.evaluate(_RURAL_EVALUATION)

        assert isinstance(assessment, SafetyAssessment)
        assert assessment.safety_score == 50
        assert assessment.confidence == 20
        assert "fallback" in assessment.reasoning.lower()

    @pytest.mark.asyncio
    async def test_missing_required_fields_returns_neutral_fallback(self) -> None:
        reasoner = _make_reasoner()
        incomplete = {"safety_score": 70}  # missing confidence, reasoning, etc.
        _stub_call_bedrock(reasoner, json.dumps(incomplete))

        assessment = await reasoner.evaluate(_RURAL_EVALUATION)

        assert assessment.safety_score == 50
        assert assessment.confidence == 20

    @pytest.mark.asyncio
    async def test_markdown_fenced_json_is_parsed_correctly(self) -> None:
        reasoner = _make_reasoner()
        fenced = "```json\n" + json.dumps(_VALID_BEDROCK_RESPONSE) + "\n```"
        _stub_call_bedrock(reasoner, fenced)

        assessment = await reasoner.evaluate(_URBAN_EVALUATION)

        assert assessment.safety_score == 80
        assert assessment.confidence == 88

    @pytest.mark.asyncio
    async def test_plain_markdown_fence_without_language_tag(self) -> None:
        reasoner = _make_reasoner()
        fenced = "```\n" + json.dumps(_VALID_BEDROCK_RESPONSE) + "\n```"
        _stub_call_bedrock(reasoner, fenced)

        assessment = await reasoner.evaluate(_URBAN_EVALUATION)

        assert assessment.safety_score == 80

    @pytest.mark.asyncio
    async def test_empty_response_returns_neutral_fallback(self) -> None:
        reasoner = _make_reasoner()
        _stub_call_bedrock(reasoner, "")

        assessment = await reasoner.evaluate(_RURAL_EVALUATION)

        assert assessment.safety_score == 50
        assert assessment.confidence == 20


class TestBedrockSafetyReasonerHealthCheck:
    @pytest.mark.asyncio
    async def test_health_check_returns_true_on_success(self) -> None:
        reasoner = _make_reasoner()
        _stub_call_bedrock(reasoner, '{"status": "ok"}')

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
        with patch("asyncio.to_thread", new=lambda fn, **kw: _sync_to_coro(fn, **kw)):
            result = await reasoner.health_check()

        assert result is False

    @pytest.mark.asyncio
    async def test_health_check_returns_false_on_botocore_error(self) -> None:
        from botocore.exceptions import BotoCoreError

        reasoner = _make_reasoner()
        reasoner._client.invoke_model.side_effect = BotoCoreError()
        with patch("asyncio.to_thread", new=lambda fn, **kw: _sync_to_coro(fn, **kw)):
            result = await reasoner.health_check()

        assert result is False

    @pytest.mark.asyncio
    async def test_health_check_does_not_raise(self) -> None:
        reasoner = _make_reasoner()
        reasoner._client.invoke_model.side_effect = Exception("Unexpected error")
        with patch("asyncio.to_thread", new=lambda fn, **kw: _sync_to_coro(fn, **kw)):
            result = await reasoner.health_check()

        assert result is False
