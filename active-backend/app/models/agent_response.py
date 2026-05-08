from typing import Literal

from pydantic import BaseModel


class MapPin(BaseModel):
    place_id: str
    label: str
    latitude: float | None = None
    longitude: float | None = None


class RouteSegment(BaseModel):
    encoded_polyline: str
    distance_meters: int
    duration_seconds: int
    safety_score: int
    safety_reasoning: str
    risk_factors: list[str] = []
    positive_factors: list[str] = []


class RouteData(BaseModel):
    primary_route: RouteSegment
    alternatives: list[RouteSegment] = []
    origin: tuple[float, float]
    destination: tuple[float, float]
    destination_name: str = ""
    travel_mode: str


class AgentResponse(BaseModel):
    request_id: str
    mode: Literal["informational", "companion", "monitor", "safety"]
    reply_text: str
    tts_text: str
    map_pins: list[MapPin] = []
    route_data: RouteData | None = None
    processing_time_ms: int
    timestamp: str
