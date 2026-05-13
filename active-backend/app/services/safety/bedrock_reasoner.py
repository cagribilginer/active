from __future__ import annotations

import json
import re
from typing import TYPE_CHECKING

from app.models.safety import RouteEvaluation, SafetyAssessment
from app.services.safety_interface import ISafetyReasoner
from app.services.safety.prompts import load_safety_reasoning_prompt
from app.utils import logging as log

if TYPE_CHECKING:
    from app.services.bedrock_client import BedrockClient

_NEUTRAL_ASSESSMENT = SafetyAssessment(
    safety_score=50,
    confidence=20,
    reasoning="Safety assessment unavailable. A neutral score has been assigned as a fallback.",
    risk_factors=["Assessment service error"],
    positive_factors=[],
)


class BedrockSafetyReasoner(ISafetyReasoner):
    def __init__(self, bedrock_client: BedrockClient) -> None:
        self._client = bedrock_client
        self._system_prompt = load_safety_reasoning_prompt()
        log.AGENT.info("[SAFETY] BedrockSafetyReasoner initialised")

    async def evaluate(
        self, evaluation: RouteEvaluation, time_of_day: str | None = None
    ) -> SafetyAssessment:
        if not evaluation.route_id:
            raise ValueError("route_id must not be empty")
        if evaluation.distance_meters < 0:
            raise ValueError("distance_meters must be non-negative")
        if evaluation.duration_seconds < 0:
            raise ValueError("duration_seconds must be non-negative")

        log.AGENT.info(
            f"[SAFETY] Evaluating route_id={evaluation.route_id} "
            f"type={evaluation.route_type} distance={evaluation.distance_meters}m "
            f"time_of_day={time_of_day or 'unknown'}"
        )

        user_message = self._format_route_for_llm(evaluation, time_of_day=time_of_day)
        response_text = await self._client.generate_json(
            system_prompt=self._system_prompt,
            user_message=user_message,
            model_tier="fast",
        )

        assessment = self._parse_response(response_text)
        log.AGENT.info(
            f"[SAFETY] route_id={evaluation.route_id} "
            f"score={assessment.safety_score} confidence={assessment.confidence}"
        )
        return assessment

    async def health_check(self) -> bool:
        try:
            await self._client.generate_json(
                system_prompt="You are a health check assistant.",
                user_message='Respond with: {"status": "ok"}',
                model_tier="fast",
            )
            return True
        except Exception as exc:
            log.AGENT.warning(f"[SAFETY] Health check failed: {exc}")
            return False

    def _format_route_for_llm(
        self, evaluation: RouteEvaluation, time_of_day: str | None = None
    ) -> str:
        distance_km = evaluation.distance_meters / 1000
        duration_min = evaluation.duration_seconds // 60
        waypoint_count = len(evaluation.route_geometry)
        terrain = ", ".join(evaluation.terrain_types) if evaluation.terrain_types else "unspecified"

        time_line = (
            f"Local time of day: {time_of_day} (24h HH:MM — factor day/night context into the score)\n"
            if time_of_day
            else ""
        )

        return (
            f"Route ID: {evaluation.route_id}\n"
            f"Type: {evaluation.route_type}\n"
            f"Distance: {distance_km:.2f} km\n"
            f"Estimated duration: {duration_min} minutes\n"
            f"Waypoints: {waypoint_count}\n"
            f"Terrain: {terrain}\n"
            f"{time_line}"
            f"Origin: {evaluation.origin[0]:.6f}, {evaluation.origin[1]:.6f}\n"
            f"Destination: {evaluation.destination[0]:.6f}, {evaluation.destination[1]:.6f}"
        )

    def _parse_response(self, response_text: str) -> SafetyAssessment:
        cleaned = re.sub(r"^```(?:json)?\s*\n?", "", response_text, flags=re.IGNORECASE)
        cleaned = re.sub(r"\n?```\s*$", "", cleaned).strip()

        try:
            data = json.loads(cleaned)
        except json.JSONDecodeError as exc:
            log.AGENT.warning(f"[SAFETY] Failed to parse JSON: {exc} — returning neutral")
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
            log.AGENT.warning(f"[SAFETY] Invalid assessment fields: {exc} — returning neutral")
            return _NEUTRAL_ASSESSMENT
