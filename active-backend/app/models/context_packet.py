import re
from typing import Literal

from pydantic import BaseModel, ConfigDict, field_validator


class ScreenPosition(BaseModel):
    x: float
    y: float


class ArTapData(BaseModel):
    place_id: str
    screen_position: ScreenPosition | None = None
    confidence: float | None = None


class InputData(BaseModel):
    modality: Literal["voice", "ar_tap", "text", "auto"]
    text: str
    language: str = "en"
    ar_tap: ArTapData | None = None
    place_id: str | None = None


class LocationData(BaseModel):
    latitude: float
    longitude: float
    accuracy_meters: float | None = None
    heading: float | None = None
    speed_mps: float | None = None


class WeatherData(BaseModel):
    condition: Literal["clear", "cloudy", "rain", "snow", "fog", "hot", "cold", "storm"]
    temperature_c: float | None = None
    humidity_pct: float | None = None


class PhysicalContext(BaseModel):
    time_of_day: str
    step_count: int | None = None
    weather: WeatherData | None = None
    battery_level: float | None = None

    @field_validator("time_of_day")
    @classmethod
    def validate_time_of_day(cls, v: str) -> str:
        if not re.match(r"^\d{2}:\d{2}$", v):
            raise ValueError("time_of_day must be in HH:MM format (e.g. '15:32')")
        return v


class HistoryTurn(BaseModel):
    role: Literal["user", "assistant"]
    text: str


class UserPreferences(BaseModel):
    interests: list[str] = []
    avoidances: list[str] = []
    pace: str | None = None
    safety_routing: bool = True
    voice: str | None = None


class ContextPacket(BaseModel):
    model_config = ConfigDict(extra="ignore")

    user_id: str
    session_id: str
    request_id: str
    timestamp: str
    input: InputData
    location: LocationData
    physical: PhysicalContext
    history: list[HistoryTurn] = []
    preferences: UserPreferences | None = None
