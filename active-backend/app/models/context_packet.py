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
    """User preferences shipped inline in each context packet.

    Phase C — canonical source for profile data is ``profiles.profile_data``
    in Supabase, fetched server-side in the pre-graph stage. The following
    fields are accepted for backward compatibility but are NOT consulted on
    read (the prompt builder reads them only when the Supabase fetch returned
    ``None``, as a defensive fallback):

      * ``interests``
      * ``avoidances``
      * ``pace``
      * ``voice``

    The Flutter team can drop them from ``_buildPreferencesPayload`` in a
    follow-up release.

    The single field that REMAINS authoritative on the packet is
    ``safety_routing`` — its semantics are "right now, this session, do I
    want safety-scored routes?", which demands per-request freshness rather
    than a 10-min cached profile read.
    """
    interests: list[str] = []   # deprecated read-side — see class docstring
    avoidances: list[str] = []  # deprecated read-side
    pace: str | None = None     # deprecated read-side
    safety_routing: bool = True
    voice: str | None = None    # deprecated read-side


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
