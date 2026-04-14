"""
Shared fixtures for integration tests.

Provides mock services (FakeRedis, FakeSupabase, FakeGeminiClient) and a
TestClient wired with a mock lifespan so no real external services are needed.
"""
import json
from collections.abc import AsyncGenerator
from contextlib import asynccontextmanager
from pathlib import Path

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.agent.runner import AgentRunner
from app.api.dependencies import limiter, verify_api_key
from app.api.v1.routes import router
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


class FakeSupabase:
    """In-memory Supabase replacement."""

    def __init__(self) -> None:
        self._profiles: dict[str, UserProfileRow] = {}
        self._chat_history: list = []

    async def get_user_profile(self, user_id: str) -> UserProfileRow | None:
        return self._profiles.get(user_id)

    async def upsert_user_profile(self, profile: UserProfileRow) -> None:
        self._profiles[profile.user_id] = profile

    async def insert_chat_turn(self, row: object) -> None:
        self._chat_history.append(row)

    async def get_chat_history(self, session_id: str, limit: int = 20) -> list:
        return []


class FakeGeminiClient:
    """
    Simulates a Gemini tool loop without hitting the real API.

    Calls tool_executor with evaluate_context_rules → get_place_details →
    get_user_profile, then returns a fixed reply string.
    """

    def setup(self, tool_definitions: list[dict]) -> None:
        pass

    async def generate_with_tool_loop(
        self,
        system_prompt: str,
        user_message: str,
        history: list[dict] | None,
        tool_executor: object,
    ) -> str:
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


# ── Fixture instances ─────────────────────────────────────────────────────────

@pytest.fixture
def mock_redis() -> FakeRedis:
    return FakeRedis()


@pytest.fixture
def mock_supabase() -> FakeSupabase:
    return FakeSupabase()


@pytest.fixture
def mock_gemini_client() -> FakeGeminiClient:
    return FakeGeminiClient()


# ── TestClient with mock lifespan ─────────────────────────────────────────────

@pytest.fixture
def client(
    mock_redis: FakeRedis,
    mock_supabase: FakeSupabase,
    mock_gemini_client: FakeGeminiClient,
) -> TestClient:
    @asynccontextmanager
    async def mock_lifespan(app: FastAPI) -> AsyncGenerator[None, None]:
        context_rules_tool = ContextRulesTool()
        places_tool = PlacesTool(mock_redis, "test_api_key")  # type: ignore[arg-type]
        user_profile_tool = UserProfileTool(mock_supabase)  # type: ignore[arg-type]
        update_profile_tool = UpdateUserProfileTool(mock_supabase)  # type: ignore[arg-type]

        tools = {
            context_rules_tool.name: context_rules_tool,
            places_tool.name: places_tool,
            user_profile_tool.name: user_profile_tool,
            update_profile_tool.name: update_profile_tool,
        }

        app.state.redis = mock_redis
        app.state.supabase = mock_supabase
        app.state.gemini = mock_gemini_client
        app.state.tools = tools
        app.state.agent_runner = AgentRunner(mock_gemini_client, tools)  # type: ignore[arg-type]
        app.state.limiter = limiter
        yield

    test_app = FastAPI(lifespan=mock_lifespan)
    register_exception_handlers(test_app)
    # Bypass API key auth in all integration tests
    test_app.dependency_overrides[verify_api_key] = lambda: None
    test_app.include_router(router, prefix="/v1")

    with TestClient(test_app) as c:
        return c
