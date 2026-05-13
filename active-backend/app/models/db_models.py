from pydantic import BaseModel


class ChatHistoryRow(BaseModel):
    id: str | None = None
    user_id: str
    session_id: str
    role: str
    content: str
    mode: str | None = None
    context_snapshot: dict | None = None
    created_at: str | None = None


class UserProfileRow(BaseModel):
    user_id: str
    display_name: str | None = None
    preferred_language: str = "en"
    interests: list[str] = []
    avoidances: list[str] = []
    pace_preference: str = "moderate"
    # Phase C — fields sourced from Flutter's nested UserProfile JSON
    # (profiles.profile_data) via ``profile_adapter.profile_data_to_row``.
    health_conditions: list[str] = []
    dietary_needs: list[str] = []
    likes: list[str] = []
    dislikes: list[str] = []
    safety_routing: bool = True
    voice: str | None = None
    visited_place_ids: list[str] = []
    visited_place_names: dict = {}   # place_id → human-readable name, e.g. {"ChIJ...": "Hagia Sophia"}
    updated_at: str | None = None
