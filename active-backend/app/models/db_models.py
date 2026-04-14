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
    visited_place_ids: list[str] = []
    updated_at: str | None = None
