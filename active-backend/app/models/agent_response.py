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


class RouteIntent(BaseModel):
    """Captured destination from a route request the user made via chat while
    safety routing was disabled. The backend does not compute the route — the
    frontend uses this hint to invoke its direct (Google) routing service so
    the user still sees a polyline on the minimap without backend scoring.
    """
    destination_latitude: float
    destination_longitude: float
    origin_latitude: float | None = None
    origin_longitude: float | None = None
    destination_name: str = ""
    travel_mode: str = "walk"


class AgentResponse(BaseModel):
    request_id: str
    mode: Literal["informational", "companion", "monitor", "safety"]
    reply_text: str
    tts_text: str
    voice: str | None = None
    performance_prompt: str | None = None
    # Phase D — when true (monitor mode only, today), the client MUST treat
    # this response as a no-op: no chat bubble, no TTS, no UI update. The
    # backend has already skipped chat_history persistence and memory store
    # for this turn. Default False keeps existing clients unaffected.
    suppress: bool = False
    map_pins: list[MapPin] = []
    route_data: RouteData | None = None
    route_intent: RouteIntent | None = None
    processing_time_ms: int
    timestamp: str
