from __future__ import annotations

from typing import TYPE_CHECKING

from app.models.safety import RouteEvaluation, SafetyAssessment
from app.utils import logging as log

if TYPE_CHECKING:
    from app.services.safety_interface import ISafetyReasoner


class MonitorAgent:
    def __init__(self, safety_reasoner: ISafetyReasoner) -> None:
        self._reasoner = safety_reasoner

    async def evaluate_route_safety(self, routes: list[dict]) -> dict:
        """Score multiple routes and return the safest as primary plus alternatives."""
        log.AGENT.info(f"[MONITOR] evaluate_route_safety called with {len(routes)} route(s)")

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
            assessment = await self._reasoner.evaluate(evaluation)
            log.AGENT.info(
                f"[MONITOR] Route {route['id']!r} scored {assessment.safety_score} "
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
            f"[MONITOR] Primary route={primary_route['id']!r} "
            f"score={primary_assessment.safety_score}, "
            f"alternatives={len(alternatives)}"
        )
        return {
            "primary_route": primary_route,
            "primary_assessment": primary_assessment.model_dump(),
            "alternatives": alternatives,
        }

    async def check_current_location_safety(self, location: tuple, context: dict) -> dict:
        """Check whether the user's current location requires a safety alert."""
        lat, lng = location
        log.AGENT.info(f"[MONITOR] check_current_location_safety for ({lat}, {lng})")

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

        assessment = await self._reasoner.evaluate(evaluation)
        score = assessment.safety_score

        if score < 50:
            severity = "high" if score < 30 else "medium"
            log.AGENT.warning(
                f"[MONITOR] Safety alert — score={score} severity={severity!r}"
            )
            return {
                "alert": True,
                "message": assessment.reasoning,
                "severity": severity,
                "safety_score": score,
            }

        return {"alert": False}
