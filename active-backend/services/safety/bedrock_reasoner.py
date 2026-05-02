import asyncio
import json
import logging
import re

import boto3
from botocore.exceptions import BotoCoreError, ClientError

from app.models.safety import RouteEvaluation, SafetyAssessment
from app.services.safety_interface import ISafetyReasoner
from services.safety.prompts import load_safety_reasoning_prompt

_log = logging.getLogger("[SAFETY_REASONER]")
if not _log.handlers:
    import sys
    _h = logging.StreamHandler(sys.stdout)
    _h.setFormatter(logging.Formatter("[SAFETY_REASONER] %(message)s"))
    _log.addHandler(_h)
    _log.setLevel(logging.INFO)
    _log.propagate = False

_MAX_TOKENS = 512
_NEUTRAL_ASSESSMENT = SafetyAssessment(
    safety_score=50,
    confidence=20,
    reasoning="Safety assessment unavailable. A neutral score has been assigned as a fallback.",
    risk_factors=["Assessment service error"],
    positive_factors=[],
)


class BedrockSafetyReasoner(ISafetyReasoner):
    def __init__(
        self,
        region: str = "eu-west-1",
        model_id: str = "eu.anthropic.claude-haiku-4-5-20251001-v1:0",
    ) -> None:
        self._region = region
        self._model_id = model_id
        self._client = boto3.client("bedrock-runtime", region_name=region)
        self._system_prompt = load_safety_reasoning_prompt()
        _log.info(f"Initialized with model={model_id} region={region}")

    async def evaluate(self, evaluation: RouteEvaluation) -> SafetyAssessment:
        if not evaluation.route_id:
            raise ValueError("route_id must not be empty")
        if evaluation.distance_meters < 0:
            raise ValueError("distance_meters must be non-negative")
        if evaluation.duration_seconds < 0:
            raise ValueError("duration_seconds must be non-negative")

        _log.info(f"Evaluating route_id={evaluation.route_id} type={evaluation.route_type} distance={evaluation.distance_meters}m")

        user_message = self._format_route_for_llm(evaluation)
        _log.info(f"Formatted route description for route_id={evaluation.route_id}")

        response_text = await self._call_bedrock(self._system_prompt, user_message)
        _log.info(f"Received Bedrock response for route_id={evaluation.route_id}")

        assessment = self._parse_response(response_text)
        _log.info(f"Parsed assessment for route_id={evaluation.route_id}: score={assessment.safety_score} confidence={assessment.confidence}")
        return assessment

    async def health_check(self) -> bool:
        try:
            _log.info("Running health check")
            await self._call_bedrock(
                "You are a health check assistant.",
                "Respond with: {\"status\": \"ok\"}",
            )
            _log.info("Health check passed")
            return True
        except Exception as exc:
            _log.warning(f"Health check failed: {exc}")
            return False

    async def _call_bedrock(self, system_prompt: str, user_message: str) -> str:
        body = json.dumps({
            "anthropic_version": "bedrock-2023-05-31",
            "max_tokens": _MAX_TOKENS,
            "system": [
                {
                    "type": "text",
                    "text": system_prompt,
                    "cache_control": {"type": "ephemeral"},
                }
            ],
            "messages": [
                {"role": "user", "content": user_message}
            ],
        })

        try:
            response = await asyncio.to_thread(
                self._client.invoke_model,
                modelId=self._model_id,
                body=body,
                contentType="application/json",
                accept="application/json",
            )
        except ClientError as exc:
            code = exc.response["Error"]["Code"]
            _log.error(f"Bedrock ClientError {code}: {exc}")
            raise RuntimeError(f"Bedrock API error: {code}") from exc
        except BotoCoreError as exc:
            _log.error(f"BotoCoreError: {exc}")
            raise RuntimeError("Bedrock connectivity error") from exc

        payload = json.loads(response["body"].read())
        content = payload.get("content", [])
        text = "".join(block.get("text", "") for block in content if block.get("type") == "text")
        return text.strip()

    def _format_route_for_llm(self, evaluation: RouteEvaluation) -> str:
        distance_km = evaluation.distance_meters / 1000
        duration_min = evaluation.duration_seconds // 60
        waypoint_count = len(evaluation.route_geometry)
        terrain = ", ".join(evaluation.terrain_types) if evaluation.terrain_types else "unspecified"

        return (
            f"Route ID: {evaluation.route_id}\n"
            f"Type: {evaluation.route_type}\n"
            f"Distance: {distance_km:.2f} km\n"
            f"Estimated duration: {duration_min} minutes\n"
            f"Waypoints: {waypoint_count}\n"
            f"Terrain: {terrain}\n"
            f"Origin: {evaluation.origin[0]:.6f}, {evaluation.origin[1]:.6f}\n"
            f"Destination: {evaluation.destination[0]:.6f}, {evaluation.destination[1]:.6f}"
        )

    def _parse_response(self, response_text: str) -> SafetyAssessment:
        # Strip markdown code fences if present
        cleaned = re.sub(r"^```(?:json)?\s*\n?", "", response_text, flags=re.IGNORECASE)
        cleaned = re.sub(r"\n?```\s*$", "", cleaned).strip()

        try:
            data = json.loads(cleaned)
        except json.JSONDecodeError as exc:
            _log.warning(f"Failed to parse JSON response: {exc} — returning neutral assessment")
            return _NEUTRAL_ASSESSMENT

        try:
            return SafetyAssessment(
                safety_score=int(data["safety_score"]),
                confidence=int(data["confidence"]),
                reasoning=str(data["reasoning"]),
                risk_factors=list(data.get("risk_factors", [])),
                positive_factors=list(data.get("positive_factors", [])),
            )
        except (KeyError, ValueError, TypeError) as exc:
            _log.warning(f"Invalid assessment fields: {exc} — returning neutral assessment")
            return _NEUTRAL_ASSESSMENT
