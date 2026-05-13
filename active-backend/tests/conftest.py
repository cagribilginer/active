"""
Shared fixtures for integration tests.

Provides mock services (FakeRedis, FakeSupabase, FakeBedrockClient) and a
TestClient wired with a mock lifespan so no real external services are needed.
"""
import json
from collections.abc import AsyncGenerator
from contextlib import asynccontextmanager
from pathlib import Path

import pytest
from fastapi import FastAPI, Request
from fastapi.testclient import TestClient

from app.agent.runner import AgentRunner
from app.api.dependencies import limiter
from app.api.v1.routes import router
from app.middleware.supabase_auth import require_supabase_user
from app.models.db_models import UserProfileRow
from app.tools.context_rules import ContextRulesTool
from app.tools.places import PlacesTool
from app.tools.user_profile import UpdateUserProfileTool, UserProfileTool
from app.utils.errors import register_exception_handlers

PACKETS_DIR = Path(__file__).parent / "dummy_packets"

_FAKE_REPLY = (
    "The Hagia Sophia was built in 537 AD as a cathedral. "
    "It's one of Istanbul's most iconic landmarks."
)


# ── Packet fixtures ───────────────────────────────────────────────────────────

@pytest.fixture
def hagia_sophia_packet_dict() -> dict:
    with open(PACKETS_DIR / "istanbul_hagia_sophia.json") as f:
        return json.load(f)


@pytest.fixture
def voice_tired_packet_dict() -> dict:
    with open(PACKETS_DIR / "istanbul_voice_tired.json") as f:
        return json.load(f)


# ── Fake service classes ──────────────────────────────────────────────────────

class FakeRedis:
    """In-memory Redis replacement."""

    def __init__(self) -> None:
        self._store: dict = {}
        self._client: object | None = None  # health check reads this

    async def connect(self) -> None:
        pass

    async def close(self) -> None:
        pass

    async def get_cached(self, key: str) -> dict | None:
        return self._store.get(key)

    async def set_cached(self, key: str, value: dict, ttl_seconds: int = 86400) -> None:
        self._store[key] = value

    async def delete_cached(self, key: str) -> None:
        self._store.pop(key, None)

    async def acquire_lock(self, lock_key: str, ttl_seconds: int = 10) -> bool:
        if lock_key in self._store:
            return False
        self._store[lock_key] = "1"
        return True

    async def release_lock(self, lock_key: str) -> None:
        self._store.pop(lock_key, None)


class FakeSupabase:
    """In-memory Supabase replacement.

    Phase C: profiles are stored as Flutter-shape JSON in ``self._profile_data``
    (mirroring the real ``profiles.profile_data`` column). The adapter runs
    on read so tests exercise the full code path. Writes accept the new flat
    patch dict API.
    """

    def __init__(self) -> None:
        self._profile_data: dict[str, dict] = {}
        self._chat_history: list = []

    async def get_user_profile(self, user_id: str) -> UserProfileRow | None:
        from app.services.profile_adapter import profile_data_to_row
        raw = self._profile_data.get(user_id)
        if raw is None:
            return None
        return profile_data_to_row(raw, user_id)

    async def get_user_profile_cached(
        self, user_id: str, redis: object, ttl_seconds: int = 600,
    ) -> UserProfileRow | None:
        # Tests that don't specifically exercise caching just delegate.
        return await self.get_user_profile(user_id)

    async def upsert_user_profile(
        self, user_id: str, patch: dict, redis: object | None = None,
    ) -> None:
        from app.services.profile_adapter import deep_merge, row_patch_to_json_patch
        if not patch:
            return
        json_patch = row_patch_to_json_patch(patch)
        existing = self._profile_data.get(user_id) or {}
        self._profile_data[user_id] = deep_merge(existing, json_patch)
        if redis is not None:
            try:
                await redis.delete_cached(f"profile:{user_id}")  # type: ignore[attr-defined]
            except Exception:
                pass

    # ── Test helpers ──────────────────────────────────────────────────────────

    def seed_profile_data(self, user_id: str, profile_data: dict) -> None:
        """Pre-populate the JSON blob for a user. Matches Flutter's wire shape."""
        self._profile_data[user_id] = dict(profile_data)

    async def insert_chat_turn(self, row: object) -> None:
        self._chat_history.append(row)

    async def get_chat_history(self, session_id: str, limit: int = 20) -> list:
        return []


class FakeMemoryService:
    """No-op memory service for tests (MEMORY_ENABLED=false behaviour)."""

    async def retrieve_relevant_memories(
        self, user_id: str, query: str, top_k: int = 3
    ) -> list[str]:
        return []

    async def store_session_memory(
        self, user_id: str, session_id: str, summary: str
    ) -> None:
        pass

    async def ensure_collection(self) -> None:
        pass


class FakeSafetyAgent:
    """No-op SafetyAgent for tests — always returns safe."""

    async def check_current_location_safety(
        self, location: tuple, context: dict, time_of_day: str | None = None
    ) -> dict:
        return {"alert": False}

    async def evaluate_route_safety(
        self, routes: list[dict], time_of_day: str | None = None
    ) -> dict:
        return {
            "primary_route": routes[0] if routes else {},
            "primary_assessment": {"safety_score": 75, "confidence": 80, "reasoning": "Test.", "risk_factors": [], "positive_factors": []},
            "alternatives": [],
        }


class FakeBedrockClient:
    """
    Simulates a Claude (via Bedrock) supervisor + tool loop without hitting the real API.

    generate_json: returns routing mode based on modality in user_message.
    generate_with_tool_loop: exercises tools and returns a fixed reply.
    Accepts (and ignores) an optional model_tier kwarg for parity with the real client.
    """

    def setup(self, tool_definitions: list[dict]) -> None:
        pass

    async def generate_json(
        self,
        system_prompt: str,
        user_message: str,
        model_tier: str = "fast",
        max_tokens: int = 1024,
    ) -> str:
        import json as _json
        if "modality=ar_tap" in user_message:
            return _json.dumps({"mode": "informational"})
        if "modality=auto" in user_message:
            return _json.dumps({"mode": "monitor"})
        return _json.dumps({"mode": "companion"})

    async def generate_with_tool_loop(
        self,
        system_prompt: str,
        user_message: str,
        history: list[dict] | None,
        tool_executor: object,
        model_tier: str = "fast",
        max_tokens: int = 1024,
    ) -> str:
        # Phase D — monitor agent + auto modality test hook. A packet whose
        # user-message text contains the trigger ``no_message_test`` causes
        # the fake to skip place lookups (info/safety tools wouldn't be in
        # monitor mode anyway) and return the sentinel that the monitor
        # node detects.
        if "no_message_test" in user_message:
            await tool_executor(  # type: ignore[operator]
                "evaluate_context_rules",
                {"time_of_day": "15:00", "step_count": 6200},
            )
            return "__no_message__"

        await tool_executor(  # type: ignore[operator]
            "evaluate_context_rules",
            {"time_of_day": "15:00", "step_count": 6200},
        )
        await tool_executor(  # type: ignore[operator]
            "get_place_details",
            {"place_id": "ChIJJxwBkr65yhQRrk9EN29vbiM"},
        )
        await tool_executor(  # type: ignore[operator]
            "get_user_profile",
            {"user_id": "usr_mert_42"},
        )
        return _FAKE_REPLY

    async def generate_with_tool_loop_stream(
        self,
        system_prompt: str,
        user_message: str,
        history: list[dict] | None,
        tool_executor: object,
        model_tier: str = "fast",
        max_tokens: int = 1024,
    ):
        reply = await self.generate_with_tool_loop(
            system_prompt=system_prompt,
            user_message=user_message,
            history=history,
            tool_executor=tool_executor,
            model_tier=model_tier,
            max_tokens=max_tokens,
        )
        halfway = max(1, len(reply) // 2)
        yield {"type": "text_delta", "text": reply[:halfway]}
        yield {"type": "text_delta", "text": reply[halfway:]}


# ── Fixture instances ─────────────────────────────────────────────────────────

@pytest.fixture
def mock_redis() -> FakeRedis:
    return FakeRedis()


@pytest.fixture
def mock_supabase() -> FakeSupabase:
    return FakeSupabase()


@pytest.fixture
def mock_llm_client() -> FakeBedrockClient:
    return FakeBedrockClient()


@pytest.fixture
def mock_memory_service() -> FakeMemoryService:
    return FakeMemoryService()


# ── TestClient with mock lifespan ─────────────────────────────────────────────

@pytest.fixture
def client(
    mock_redis: FakeRedis,
    mock_supabase: FakeSupabase,
    mock_llm_client: FakeBedrockClient,
    mock_memory_service: FakeMemoryService,
) -> TestClient:
    @asynccontextmanager
    async def mock_lifespan(app: FastAPI) -> AsyncGenerator[None, None]:
        context_rules_tool = ContextRulesTool()
        places_tool = PlacesTool(mock_redis, "test_api_key")  # type: ignore[arg-type]
        user_profile_tool = UserProfileTool(mock_supabase, mock_redis)  # type: ignore[arg-type]
        update_profile_tool = UpdateUserProfileTool(mock_supabase, mock_redis)  # type: ignore[arg-type]

        tools = {
            context_rules_tool.name: context_rules_tool,
            places_tool.name: places_tool,
            user_profile_tool.name: user_profile_tool,
            update_profile_tool.name: update_profile_tool,
        }

        app.state.redis = mock_redis
        app.state.supabase = mock_supabase
        app.state.llm = mock_llm_client
        app.state.tools = tools
        app.state.memory_service = mock_memory_service
        app.state.safety_agent = FakeSafetyAgent()
        app.state.limiter = limiter
        yield

    async def _bypass_auth(request: Request) -> str:
        request.state.user_id = "test-user"
        return "test-user"

    test_app = FastAPI(lifespan=mock_lifespan)
    register_exception_handlers(test_app)
    test_app.dependency_overrides[require_supabase_user] = _bypass_auth
    test_app.include_router(router, prefix="/v1")

    with TestClient(test_app) as c:
        return c
