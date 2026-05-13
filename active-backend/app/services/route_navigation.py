import asyncio

from app.services.redis_client import RedisClient
from app.services.routes_client import fetch_route_alternatives
from app.services.safety.safety_agent import SafetyAgent
from app.utils import logging as log


async def get_safe_routes(
    origin: tuple[float, float],
    destination: tuple[float, float],
    mode: str,
    api_key: str,
    redis: RedisClient,
    safety_agent: SafetyAgent,
    time_of_day: str | None = None,
) -> dict:
    """Fetch route alternatives from Google and score each for safety.

    ``time_of_day`` (``HH:MM``) is forwarded to the SafetyAgent so identical
    routes can score differently at night vs daytime.

    Returns a dict with:
        primary_route: safest route with encoded_polyline + safety data
        alternatives: other routes ranked by safety score (descending)
        origin, destination, travel_mode
    """
    routes = await fetch_route_alternatives(
        origin=origin,
        destination=destination,
        mode=mode,
        api_key=api_key,
        redis=redis,
    )

    if not routes:
        log.TOOLS.warning("No routes returned from Google Routes API")
        return {
            "primary_route": None,
            "alternatives": [],
            "origin": list(origin),
            "destination": list(destination),
            "travel_mode": mode,
        }

    scored = await safety_agent.evaluate_route_safety(routes, time_of_day=time_of_day)

    primary_route = scored["primary_route"]
    primary_assessment = scored["primary_assessment"]

    primary = {
        "encoded_polyline": primary_route["encoded_polyline"],
        "distance_meters": primary_route["distance_meters"],
        "duration_seconds": primary_route["duration_seconds"],
        "safety_score": primary_assessment["safety_score"],
        "safety_reasoning": primary_assessment["reasoning"],
        "risk_factors": primary_assessment.get("risk_factors", []),
        "positive_factors": primary_assessment.get("positive_factors", []),
    }

    alternatives = []
    for alt in scored.get("alternatives", []):
        alt_route = alt["route"]
        alt_assessment = alt["assessment"]
        alternatives.append({
            "encoded_polyline": alt_route["encoded_polyline"],
            "distance_meters": alt_route["distance_meters"],
            "duration_seconds": alt_route["duration_seconds"],
            "safety_score": alt_assessment["safety_score"],
            "safety_reasoning": alt_assessment["reasoning"],
            "risk_factors": alt_assessment.get("risk_factors", []),
            "positive_factors": alt_assessment.get("positive_factors", []),
        })

    log.TOOLS.info(
        f"Safe routes: primary score={primary['safety_score']}, "
        f"alternatives={len(alternatives)}"
    )

    return {
        "primary_route": primary,
        "alternatives": alternatives,
        "origin": list(origin),
        "destination": list(destination),
        "travel_mode": mode,
    }
