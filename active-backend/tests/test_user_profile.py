"""
Tests for UserProfileTool and UpdateUserProfileTool.

SupabaseClient is replaced by FakeSupabase — an in-memory store. Phase C:
profiles live as Flutter-shape JSON, read through ``profile_data_to_row``
on every call. Tests seed the JSON directly via ``seed_profile_data``.
"""
import pytest

from app.models.db_models import UserProfileRow
from app.services.profile_adapter import deep_merge, row_patch_to_json_patch
from app.tools.user_profile import UpdateUserProfileTool, UserProfileTool


# ── Fake Supabase (mirrors conftest.FakeSupabase contract) ───────────────────

class FakeSupabase:
    """In-memory Supabase stand-in. Profiles stored as Flutter-shape JSON."""

    def __init__(self) -> None:
        self._profile_data: dict[str, dict] = {}

    async def get_user_profile(self, user_id: str) -> UserProfileRow | None:
        from app.services.profile_adapter import profile_data_to_row
        raw = self._profile_data.get(user_id)
        if raw is None:
            return None
        return profile_data_to_row(raw, user_id)

    async def get_user_profile_cached(
        self, user_id: str, redis: object, ttl_seconds: int = 600,
    ) -> UserProfileRow | None:
        return await self.get_user_profile(user_id)

    async def upsert_user_profile(
        self, user_id: str, patch: dict, redis: object | None = None,
    ) -> None:
        if not patch:
            return
        json_patch = row_patch_to_json_patch(patch)
        existing = self._profile_data.get(user_id) or {}
        self._profile_data[user_id] = deep_merge(existing, json_patch)

    async def insert_chat_turn(self, row: object) -> None:
        pass

    async def get_chat_history(self, session_id: str, limit: int = 20) -> list:
        return []

    # ── Test helpers ──────────────────────────────────────────────────────────

    def seed_profile_data(self, user_id: str, profile_data: dict) -> None:
        self._profile_data[user_id] = dict(profile_data)

    def seed_flat(self, user_id: str, **fields) -> None:
        """Seed a profile from flat backend field names. Internally translates
        to Flutter-shape JSON the way a real profile_data column would look."""
        self._profile_data[user_id] = row_patch_to_json_patch(fields)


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
    fake_supabase.seed_flat(
        "usr_mert_42",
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
async def test_get_returns_new_phase_c_fields(
    get_tool: UserProfileTool, fake_supabase: FakeSupabase
) -> None:
    fake_supabase.seed_flat(
        "usr_health",
        health_conditions=["knee_injury"],
        dietary_needs=["vegetarian"],
        likes=["coffee", "jazz"],
        dislikes=["loud_music"],
    )

    result = await get_tool.execute({"user_id": "usr_health"})

    assert result["health_conditions"] == ["knee_injury"]
    assert result["dietary_needs"] == ["vegetarian"]
    assert result["likes"] == ["coffee", "jazz"]
    assert result["dislikes"] == ["loud_music"]


@pytest.mark.asyncio
async def test_get_profile_is_new_user_false_for_existing(
    get_tool: UserProfileTool, fake_supabase: FakeSupabase
) -> None:
    fake_supabase.seed_profile_data("usr_existing", {})
    result = await get_tool.execute({"user_id": "usr_existing"})
    assert result["is_new_user"] is False


# ── UpdateUserProfileTool ─────────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_update_merges_interests_without_duplicates(
    update_tool: UpdateUserProfileTool, fake_supabase: FakeSupabase
) -> None:
    fake_supabase.seed_flat("usr_mert_42", interests=["history", "architecture"])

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
        "pace_preference": "fast",
    })

    assert "street_food" in result["interests"]
    assert result["pace_preference"] == "fast"
    assert result["is_new_user"] is False
    # Profile was actually persisted
    assert "usr_brand_new" in fake_supabase._profile_data


@pytest.mark.asyncio
async def test_update_merges_avoidances_without_duplicates(
    update_tool: UpdateUserProfileTool, fake_supabase: FakeSupabase
) -> None:
    fake_supabase.seed_flat("usr_mert_42", avoidances=["crowded_places"])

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
    fake_supabase.seed_flat("usr_mert_42", visited_place_ids=["ChIJplace1"])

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
    fake_supabase.seed_flat("usr_mert_42", pace_preference="fast")

    result = await update_tool.execute({
        "user_id": "usr_mert_42",
        "pace_preference": "slow",
    })

    assert result["pace_preference"] == "slow"


@pytest.mark.asyncio
async def test_update_with_no_additions_preserves_existing(
    update_tool: UpdateUserProfileTool, fake_supabase: FakeSupabase
) -> None:
    fake_supabase.seed_flat(
        "usr_mert_42", interests=["history"], pace_preference="moderate",
    )

    result = await update_tool.execute({"user_id": "usr_mert_42"})

    # The tool returns the current state — no writes happen, nothing to merge.
    assert result["interests"] == ["history"]
    assert result["pace_preference"] == "moderate"


# ── Supabase fallback ─────────────────────────────────────────────────────────

class BrokenSupabase(FakeSupabase):
    """Simulates a Supabase client that raises on every DB call."""

    async def get_user_profile(self, user_id: str) -> None:  # type: ignore[override]
        raise ConnectionError("Supabase unreachable")

    async def upsert_user_profile(  # type: ignore[override]
        self, user_id: str, patch: dict, redis: object | None = None,
    ) -> None:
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


# ── Tool schema declarations ─────────────────────────────────────────────────

def test_get_tool_schema(get_tool: UserProfileTool) -> None:
    decl = get_tool.to_tool_schema()
    assert decl["name"] == "get_user_profile"
    assert "user_id" in decl["parameters"]["required"]


def test_update_tool_schema(update_tool: UpdateUserProfileTool) -> None:
    decl = update_tool.to_tool_schema()
    assert decl["name"] == "update_user_profile"
    assert "user_id" in decl["parameters"]["required"]
