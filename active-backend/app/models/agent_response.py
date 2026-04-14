from typing import Literal

from pydantic import BaseModel


class ArOverlay(BaseModel):
    place_id: str
    label: str
    latitude: float | None = None
    longitude: float | None = None


class AgentResponse(BaseModel):
    request_id: str
    mode: Literal["informational", "companion"]
    reply_text: str
    tts_text: str
    ar_overlays: list[ArOverlay] = []
    processing_time_ms: int
    timestamp: str
