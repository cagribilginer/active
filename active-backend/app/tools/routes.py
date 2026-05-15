from app.services.redis_client import RedisClient
from app.services.route_navigation import get_safe_routes
from app.services.safety.safety_agent import SafetyAgent
from app.tools.base import Tool
from app.utils import logging as log


class GetRouteSummaryTool(Tool):
    def __init__(self, redis_client: RedisClient, api_key: str, safety_agent: SafetyAgent) -> None:
        self._redis = redis_client
        self._api_key = api_key
        self._safety_agent = safety_agent

    @property
    def name(self) -> str:
        return "get_route_summary"

    @property
    def description(self) -> str:
        return (
            "Get walking/transit/driving route alternatives with safety scores between "
            "two points. Use when the user asks about directions, safest way to reach a "
            "destination, or how far/long to walk somewhere. Returns the safest route as "
            "primary plus alternatives, each with encoded polyline, distance, duration, "
            "safety score (0-100), reasoning, and risk/positive factors."
        )

    @property
    def parameters(self) -> dict:
        return {
            "type": "object",
            "properties": {
                "destination_latitude": {
                    "type": "number",
                    "description": "Destination latitude.",
                },
                "destination_longitude": {
                    "type": "number",
                    "description": "Destination longitude.",
                },
                "origin_latitude": {
                    "type": "number",
                    "description": "Origin latitude. Use the value from [USER CURRENT COORDINATES]. Required.",
                },
                "origin_longitude": {
                    "type": "number",
                    "description": "Origin longitude. Use the value from [USER CURRENT COORDINATES]. Required.",
                },
                "mode": {
                    "type": "string",
                    "enum": ["walk", "transit", "drive"],
                    "description": "Travel mode. Defaults to 'walk'.",
                },
            },
            "required": ["destination_latitude", "destination_longitude", "origin_latitude", "origin_longitude"],
        }

    async def execute(self, args: dict) -> dict:
        dest_lat = args.get("destination_latitude")
        dest_lng = args.get("destination_longitude")

        if dest_lat is None or dest_lng is None:
            return {"error": "destination_latitude and destination_longitude are required"}

        origin_lat = args.get("origin_latitude")
        origin_lng = args.get("origin_longitude")

        if origin_lat is None or origin_lng is None:
            return {"error": "origin_latitude and origin_longitude are required"}

        mode = args.get("mode", "walk")
        if mode not in ("walk", "transit", "drive"):
            mode = "walk"

        # Optional internal key injected by the calling node — not exposed to
        # the LLM via `parameters`. Lets SafetyNode forward `physical.time_of_day`
        # so the safety scorer can factor day/night into the result.
        time_of_day = args.get("_time_of_day")

        origin = (float(origin_lat), float(origin_lng))
        destination = (float(dest_lat), float(dest_lng))

        log.TOOLS.info(
            f"get_route_summary: ({origin[0]:.4f},{origin[1]:.4f}) → "
            f"({destination[0]:.4f},{destination[1]:.4f}) mode={mode} "
            f"time_of_day={time_of_day or 'unknown'}"
        )

        result = await get_safe_routes(
            origin=origin,
            destination=destination,
            mode=mode,
            api_key=self._api_key,
            redis=self._redis,
            safety_agent=self._safety_agent,
            time_of_day=time_of_day,
        )

        if result["primary_route"] is None:
            return {"error": "no_routes_found", "detail": "Could not fetch routes for this origin/destination pair."}

        primary = result["primary_route"]
        summary_text = (
            f"{primary['duration_seconds'] // 60} min {mode}, "
            f"{primary['distance_meters'] / 1000:.1f} km, "
            f"safety score: {primary['safety_score']}/100"
        )

        return {
            "primary_route": primary,
            "alternatives": result["alternatives"],
            "origin": result["origin"],
            "destination": result["destination"],
            "travel_mode": result["travel_mode"],
            "summary_text": summary_text,
        }
