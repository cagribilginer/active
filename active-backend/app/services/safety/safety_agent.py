from __future__ import annotations

from typing import TYPE_CHECKING

from app.models.safety import RouteEvaluation, SafetyAssessment
from app.utils import logging as log

if TYPE_CHECKING:
    from app.services.safety_interface import ISafetyReasoner


class SafetyAgent:
    def __init__(self, safety_reasoner: ISafetyReasoner) -> None:
        self._reasoner = safety_reasoner

    async def evaluate_route_safety(
        self, routes: list[dict], time_of_day: str | None = None
    ) -> dict:
        """Score multiple routes and return the safest as primary plus alternatives.

        ``time_of_day`` is the user's local time in ``HH:MM`` (24h). When
        provided, it's forwarded to the reasoner so nighttime routes through
        the same area can score lower than daytime ones.
        """
        log.AGENT.info(
            f"[SAFETY] evaluate_route_safety called with {len(routes)} route(s) "
            f"time_of_day={time_of_day or 'unknown'}"
        )

        scored: list[tuple[dict, SafetyAssessment]] = []
        for route in routes:
            evaluation = RouteEvaluation(
                route_id=route["id"],
                origin=tuple(route["origin"]),
                destination=tuple(route["destination"]),
                route_geometry=[tuple(p) for p in route["geometry"]],
                distance_meters=route["distance_meters"],
                duration_seconds=route["duration_seconds"],
                route_type=route.get("type", "mixed"),
                terrain_types=route.get("terrain_types", []),
            )
            assessment = await self._reasoner.evaluate(evaluation, time_of_day=time_of_day)
            log.AGENT.info(
                f"[SAFETY] Route {route['id']!r} scored {assessment.safety_score} "
                f"(confidence={assessment.confidence})"
            )
            scored.append((route, assessment))

        scored.sort(key=lambda x: x[1].safety_score, reverse=True)

        primary_route, primary_assessment = scored[0]
        alternatives = [
            {
                "route": r,
                "assessment": a.model_dump(),
            }
            for r, a in scored[1:3]
        ]

        log.AGENT.info(
            f"[SAFETY] Primary route={primary_route['id']!r} "
            f"score={primary_assessment.safety_score}, "
            f"alternatives={len(alternatives)}"
        )
        return {
            "primary_route": primary_route,
            "primary_assessment": primary_assessment.model_dump(),
            "alternatives": alternatives,
        }

    async def check_current_location_safety(
        self, location: tuple, context: dict, time_of_day: str | None = None
    ) -> dict:
        """Check whether the user's current location requires a safety alert."""
        lat, lng = location
        log.AGENT.info(
            f"[SAFETY] check_current_location_safety for ({lat}, {lng}) "
            f"time_of_day={time_of_day or 'unknown'}"
        )

        evaluation = RouteEvaluation(
            route_id="current_location",
            origin=(lat, lng),
            destination=(lat, lng),
            route_geometry=[(lat, lng), (lat, lng)],
            distance_meters=0,
            duration_seconds=0,
            route_type=context.get("route_type", "mixed"),
            terrain_types=context.get("terrain_types", []),
        )

        assessment = await self._reasoner.evaluate(evaluation, time_of_day=time_of_day)
        score = assessment.safety_score

        if score < 50:
            severity = "high" if score < 30 else "medium"
            log.AGENT.warning(
                f"[SAFETY] Safety alert — score={score} severity={severity!r}"
            )
            return {
                "alert": True,
                "message": assessment.reasoning,
                "severity": severity,
                "safety_score": score,
            }

        return {"alert": False}
