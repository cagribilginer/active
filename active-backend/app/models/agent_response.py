from typing import Literal

from pydantic import BaseModel


class MapPin(BaseModel):
    place_id: str
    label: str
    latitude: float | None = None
    longitude: float | None = None


class AgentResponse(BaseModel):
    request_id: str
    mode: Literal["informational", "companion", "monitor", "safety"]
    reply_text: str
    tts_text: str
    map_pins: list[MapPin] = []
    processing_time_ms: int
    timestamp: str
