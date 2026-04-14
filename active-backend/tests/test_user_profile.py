"""
Tests for UserProfileTool and UpdateUserProfileTool.

SupabaseClient is replaced by FakeSupabase — an in-memory store.
No Supabase URL, no service key, no network calls required.
"""
import pytest

from app.models.db_models import UserProfileRow
from app.tools.user_profile import UpdateUserProfileTool, UserProfileTool


# ── Fake Supabase ─────────────────────────────────────────────────────────────

class FakeSupabase:
    """In-memory Supabase stand-in keyed by user_id."""

    def __init__(self) -> None:
        self._profiles: dict[str, UserProfileRow] = {}

    async def get_user_profile(self, user_id: str) -> UserProfileRow | None:
        return self._profiles.get(user_id)

    async def upsert_user_profile(self, profile: UserProfileRow) -> None:
        self._profiles[profile.user_id] = profile

    # stub — not used by these tools but satisfies the interface
    async def insert_chat_turn(self, row: object) -> None:  # type: ignore[override]
        pass

    async def get_chat_history(self, session_id: str, limit: int = 20) -> list:
        return []


# ── Fixtures ──────────────────────────────────────────────────────────────────

@pytest.fixture
def fake_supabase() -> FakeSupabase:
    return FakeSupabase()


@pytest.fixture
def get_tool(fake_supabase: FakeSupabase) -> UserProfileTool:
    return UserProfileTool(supabase_client=fake_supabase)  # type: ignore[arg-type]


@pytest.fixture
def update_tool(fake_supabase: FakeSupabase) -> UpdateUserProfileTool:
    return UpdateUserProfileTool(supabase_client=fake_supabase)  # type: ignore[arg-type]


# ── UserProfileTool ───────────────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_get_returns_default_for_unknown_user(get_tool: UserProfileTool) -> None:
    result = await get_tool.execute({"user_id": "usr_unknown_999"})

    assert result["interests"] == []
    assert result["avoidances"] == []
    assert result["pace_preference"] == "moderate"
    assert result["visited_place_ids"] == []
    assert result["is_new_user"] is True


@pytest.mark.asyncio
async def test_get_returns_stored_profile(
    get_tool: UserProfileTool, fake_supabase: FakeSupabase
) -> None:
    fake_supabase._profiles["usr_mert_42"] = UserProfileRow(
        user_id="usr_mert_42",
        interests=["history", "architecture"],
        avoidances=["crowded_places"],
        pace_preference="moderate",
        visited_place_ids=["ChIJy5JKYE65yhQRbNhkMtBBv2M"],
    )

    result = await get_tool.execute({"user_id": "usr_mert_42"})

    assert "history" in result["interests"]
    assert "architecture" in result["interests"]
    assert "crowded_places" in result["avoidances"]
    assert result["pace_preference"] == "moderate"
    assert "ChIJy5JKYE65yhQRbNhkMtBBv2M" in result["visited_place_ids"]
    assert result["is_new_user"] is False


@pytest.mark.asyncio
async def test_get_profile_is_new_user_false_for_existing(
    get_tool: UserProfileTool, fake_supabase: FakeSupabase
) -> None:
    fake_supabase._profiles["usr_existing"] = UserProfileRow(user_id="usr_existing")
    result = await get_tool.execute({"user_id": "usr_existing"})
    assert result["is_new_user"] is False


# ── UpdateUserProfileTool ─────────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_update_merges_interests_without_duplicates(
    update_tool: UpdateUserProfileTool, fake_supabase: FakeSupabase
) -> None:
    fake_supabase._profiles["usr_mert_42"] = UserProfileRow(
        user_id="usr_mert_42",
        interests=["history", "architecture"],
    )

    result = await update_tool.execute({
        "user_id": "usr_mert_42",
        "add_interests": ["architecture", "street_food"],  # "architecture" is a duplicate
    })

    assert result["interests"] == ["history", "architecture", "street_food"]
    assert result["interests"].count("architecture") == 1


@pytest.mark.asyncio
async def test_update_creates_profile_for_new_user(
    update_tool: UpdateUserProfileTool, fake_supabase: FakeSupabase
) -> None:
    result = await update_tool.execute({
        "user_id": "usr_brand_new",
        "add_interests": ["street_food"],
        "pace_preference": "relaxed",
    })

    assert "street_food" in result["interests"]
    assert result["pace_preference"] == "relaxed"
    assert result["is_new_user"] is False
    # Profile was actually persisted
    assert "usr_brand_new" in fake_supabase._profiles


@pytest.mark.asyncio
async def test_update_merges_avoidances_without_duplicates(
    update_tool: UpdateUserProfileTool, fake_supabase: FakeSupabase
) -> None:
    fake_supabase._profiles["usr_mert_42"] = UserProfileRow(
        user_id="usr_mert_42",
        avoidances=["crowded_places"],
    )

    result = await update_tool.execute({
        "user_id": "usr_mert_42",
        "add_avoidances": ["crowded_places", "spicy_food"],
    })

    assert result["avoidances"] == ["crowded_places", "spicy_food"]
    assert result["avoidances"].count("crowded_places") == 1


@pytest.mark.asyncio
async def test_update_appends_visited_place_ids(
    update_tool: UpdateUserProfileTool, fake_supabase: FakeSupabase
) -> None:
    fake_supabase._profiles["usr_mert_42"] = UserProfileRow(
        user_id="usr_mert_42",
        visited_place_ids=["ChIJplace1"],
    )

    result = await update_tool.execute({
        "user_id": "usr_mert_42",
        "add_visited_place_ids": ["ChIJplace2", "ChIJplace3"],
    })

    assert "ChIJplace1" in result["visited_place_ids"]
    assert "ChIJplace2" in result["visited_place_ids"]
    assert "ChIJplace3" in result["visited_place_ids"]


@pytest.mark.asyncio
async def test_update_pace_preference(
    update_tool: UpdateUserProfileTool, fake_supabase: FakeSupabase
) -> None:
    fake_supabase._profiles["usr_mert_42"] = UserProfileRow(
        user_id="usr_mert_42",
        pace_preference="fast",
    )

    result = await update_tool.execute({
        "user_id": "usr_mert_42",
        "pace_preference": "relaxed",
    })

    assert result["pace_preference"] == "relaxed"


@pytest.mark.asyncio
async def test_update_with_no_additions_preserves_existing(
    update_tool: UpdateUserProfileTool, fake_supabase: FakeSupabase
) -> None:
    fake_supabase._profiles["usr_mert_42"] = UserProfileRow(
        user_id="usr_mert_42",
        interests=["history"],
        pace_preference="moderate",
    )

    result = await update_tool.execute({"user_id": "usr_mert_42"})

    assert result["interests"] == ["history"]
    assert result["pace_preference"] == "moderate"


# ── Supabase fallback ─────────────────────────────────────────────────────────

class BrokenSupabase(FakeSupabase):
    """Simulates a Supabase client that raises on every DB call."""

    async def get_user_profile(self, user_id: str) -> None:  # type: ignore[override]
        raise ConnectionError("Supabase unreachable")

    async def upsert_user_profile(self, profile: object) -> None:  # type: ignore[override]
        raise ConnectionError("Supabase unreachable")


@pytest.mark.asyncio
async def test_get_returns_fallback_when_supabase_unreachable() -> None:
    tool = UserProfileTool(supabase_client=BrokenSupabase())  # type: ignore[arg-type]
    result = await tool.execute({"user_id": "usr_any"})

    assert result["interests"] == []
    assert result["pace_preference"] == "moderate"
    assert result["profile_source"] == "default_fallback"


@pytest.mark.asyncio
async def test_update_returns_fallback_when_supabase_unreachable() -> None:
    tool = UpdateUserProfileTool(supabase_client=BrokenSupabase())  # type: ignore[arg-type]
    result = await tool.execute({"user_id": "usr_any", "add_interests": ["history"]})

    assert result["profile_source"] == "default_fallback"


# ── Gemini declarations ───────────────────────────────────────────────────────

def test_get_tool_gemini_declaration(get_tool: UserProfileTool) -> None:
    decl = get_tool.to_gemini_declaration()
    assert decl["name"] == "get_user_profile"
    assert "user_id" in decl["parameters"]["required"]


def test_update_tool_gemini_declaration(update_tool: UpdateUserProfileTool) -> None:
    decl = update_tool.to_gemini_declaration()
    assert decl["name"] == "update_user_profile"
    assert "user_id" in decl["parameters"]["required"]
