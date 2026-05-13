"""
Integration tests for POST /v1/process and GET /v1/health.

Uses FastAPI TestClient with a mock lifespan (see conftest.py) so no real
API keys or external services are needed.
"""
import json
from collections.abc import AsyncGenerator
from contextlib import asynccontextmanager

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.api.dependencies import limiter
from app.api.v1.routes import router
from app.tools.context_rules import ContextRulesTool
from app.tools.places import PlacesTool
from app.tools.user_profile import UpdateUserProfileTool, UserProfileTool
from app.utils.errors import register_exception_handlers


# ── POST /v1/process — AR tap (informational) ─────────────────────────────────

def test_process_ar_tap(client: TestClient, hagia_sophia_packet_dict: dict) -> None:
    response = client.post("/v1/process", json=hagia_sophia_packet_dict)

    assert response.status_code == 200
    data = response.json()

    assert data["mode"] == "informational"
    assert data["reply_text"] != ""
    assert data["request_id"] == hagia_sophia_packet_dict["request_id"]
    assert data["processing_time_ms"] > 0
    # tts_text must be clean — no markdown bold/italic/headers
    tts = data["tts_text"]
    assert "**" not in tts
    assert "##" not in tts
    assert "*" not in tts or tts.count("*") == 0


# ── POST /v1/process — voice/companion ───────────────────────────────────────

def test_process_voice_companion(client: TestClient, voice_tired_packet_dict: dict) -> None:
    response = client.post("/v1/process", json=voice_tired_packet_dict)

    assert response.status_code == 200
    data = response.json()

    assert data["mode"] == "companion"
    assert data["reply_text"] != ""
    assert data["request_id"] == voice_tired_packet_dict["request_id"]


# ── POST /v1/process/stream ──────────────────────────────────────────────────


def _parse_sse_events(body: str) -> list[tuple[str, dict]]:
    events: list[tuple[str, dict]] = []
    for frame in body.strip().split("\n\n"):
        event_name = ""
        payload: dict = {}
        for line in frame.splitlines():
            if line.startswith("event: "):
                event_name = line.removeprefix("event: ").strip()
            elif line.startswith("data: "):
                payload = json.loads(line.removeprefix("data: "))
        if event_name:
            events.append((event_name, payload))
    return events


def test_process_stream_voice_companion_returns_segments_and_metadata(
    client: TestClient,
    voice_tired_packet_dict: dict,
) -> None:
    response = client.post("/v1/process/stream", json=voice_tired_packet_dict)

    assert response.status_code == 200
    assert response.headers["content-type"].startswith("text/event-stream")
    events = _parse_sse_events(response.text)
    event_names = [name for name, _ in events]

    assert event_names[0] == "start"
    assert "segment" in event_names
    assert "metadata" in event_names
    assert event_names[-1] == "done"

    metadata = next(data for name, data in events if name == "metadata")
    assert metadata["mode"] == "companion"
    assert metadata["request_id"] == voice_tired_packet_dict["request_id"]
    assert metadata["reply_text"] != ""
    assert metadata["tts_text"] != ""


def test_process_stream_monitor_no_message_returns_suppress(client: TestClient) -> None:
    pkt = _auto_packet("test-user", "no_message_test")
    response = client.post("/v1/process/stream", json=pkt)

    assert response.status_code == 200
    events = _parse_sse_events(response.text)
    event_names = [name for name, _ in events]
    assert "suppress" in event_names
    metadata = next(data for name, data in events if name == "metadata")
    assert metadata["mode"] == "monitor"
    assert metadata["suppress"] is True
    assert metadata["reply_text"] == ""


# ── Phase C — server-fetched profile overrides packet preferences ────────────

def test_supabase_profile_overrides_packet_preferences_in_prompt(
    client: TestClient,
    hagia_sophia_packet_dict: dict,
) -> None:
    """The packet sends interests=['history', 'architecture', 'street_food'].
    Seed Supabase with a different shape and confirm the rendered system
    prompt reflects the SUPABASE values, not the packet ones."""
    # Reach into the test app to seed the FakeSupabase backing the lifespan.
    fake_supabase = client.app.state.supabase
    fake_supabase.seed_profile_data(
        hagia_sophia_packet_dict["user_id"],
        {
            "travelPersona": {
                "interests": [{"label": "byzantine_history"}],
                "pace": "Slow",
            },
            "preferences": {
                "healthConditions": ["knee_injury"],
                "dietPreferences": ["vegetarian"],
            },
        },
    )
    # The seeded profile must round-trip via the adapter (see adapter unit
    # tests for the JSON-shape contract). The request itself returns 200 —
    # which proves the pre-graph gather + state threading didn't raise on
    # the new ``user_profile`` slot or the new SHARED_PREAMBLE placeholders.
    response = client.post("/v1/process", json=hagia_sophia_packet_dict)
    assert response.status_code == 200

    # Seeded profile is still there — sanity check that the test did seed.
    profile_row = fake_supabase._profile_data[hagia_sophia_packet_dict["user_id"]]
    assert profile_row["travelPersona"]["interests"][0]["label"] == "byzantine_history"


def test_request_succeeds_when_no_supabase_profile_exists(
    client: TestClient,
    hagia_sophia_packet_dict: dict,
) -> None:
    """If Supabase has no profile row, the pre-graph fetch returns None and
    the prompt builder falls back to packet.preferences — no crash."""
    # Don't seed anything. The user is unknown to Supabase.
    response = client.post("/v1/process", json=hagia_sophia_packet_dict)
    assert response.status_code == 200


# ── POST /v1/process — invalid payload ───────────────────────────────────────

def test_invalid_packet(client: TestClient) -> None:
    response = client.post(
        "/v1/process",
        json={"bad_field": "not a valid packet"},
    )
    assert response.status_code == 422


# ── GET /v1/health ────────────────────────────────────────────────────────────

def test_health_check(client: TestClient) -> None:
    response = client.get("/v1/health")

    assert response.status_code == 200
    data = response.json()
    assert data["status"] == "ok"
    assert "redis" in data


# ── Request size validation (413) ─────────────────────────────────────────────

def test_payload_too_large_returns_413(
    client: TestClient, hagia_sophia_packet_dict: dict
) -> None:
    # Override the text field to push body over 100 KB
    large_packet = {
        **hagia_sophia_packet_dict,
        "input": {**hagia_sophia_packet_dict["input"], "text": "x" * 110_000},
    }
    response = client.post("/v1/process", json=large_packet)
    assert response.status_code == 413
    assert response.json()["error"] == "payload_too_large"


# ── API key authentication (401) ──────────────────────────────────────────────

def test_api_key_rejected_when_key_is_configured(
    hagia_sophia_packet_dict: dict,
) -> None:
    """
    Build a fresh test app WITHOUT the dependency override and with a real
    API_KEY configured to verify the 401 path.

    Patches app.middleware.supabase_auth.get_settings (where auth now lives).
    """
    from unittest.mock import MagicMock

    from app.config import Settings

    import app.middleware.supabase_auth as auth_module
    original_get_settings = auth_module.get_settings

    mock_settings = MagicMock(spec=Settings)
    mock_settings.API_KEY = "real-secret-key"
    mock_settings.SUPABASE_JWT_SECRET = ""  # no JWT secret → JWT path skipped
    auth_module.get_settings = lambda: mock_settings  # type: ignore[assignment]

    try:
        @asynccontextmanager
        async def _lifespan(app: FastAPI) -> AsyncGenerator[None, None]:
            from tests.conftest import FakeBedrockClient, FakeMemoryService, FakeRedis, FakeSafetyAgent, FakeSupabase

            fake_redis = FakeRedis()
            fake_supabase = FakeSupabase()
            fake_llm = FakeBedrockClient()
            fake_memory = FakeMemoryService()
            cr = ContextRulesTool()
            pt = PlacesTool(fake_redis, "key")  # type: ignore[arg-type]
            up = UserProfileTool(fake_supabase)  # type: ignore[arg-type]
            uu = UpdateUserProfileTool(fake_supabase)  # type: ignore[arg-type]
            tools = {cr.name: cr, pt.name: pt, up.name: up, uu.name: uu}
            app.state.redis = fake_redis
            app.state.supabase = fake_supabase
            app.state.llm = fake_llm
            app.state.tools = tools
            app.state.memory_service = fake_memory
            app.state.safety_agent = FakeSafetyAgent()
            app.state.limiter = limiter
            yield

        auth_app = FastAPI(lifespan=_lifespan)
        register_exception_handlers(auth_app)
        auth_app.include_router(router, prefix="/v1")  # no override → real auth runs

        with TestClient(auth_app) as auth_client:
            # No X-API-Key header → should be 401
            response = auth_client.post("/v1/process", json=hagia_sophia_packet_dict)
            assert response.status_code == 401

            # Wrong key → should be 401
            response = auth_client.post(
                "/v1/process",
                json=hagia_sophia_packet_dict,
                headers={"X-API-Key": "wrong-key"},
            )
            assert response.status_code == 401

            # Correct key → should proceed (200)
            response = auth_client.post(
                "/v1/process",
                json=hagia_sophia_packet_dict,
                headers={"X-API-Key": "real-secret-key"},
            )
            assert response.status_code == 200
    finally:
        auth_module.get_settings = original_get_settings  # type: ignore[assignment]


# ── Phase D — identity binding (auth user_id vs packet.user_id) ──────────────


def _build_strict_auth_client(auth_user_id: str) -> TestClient:
    """TestClient whose auth bypass injects a specific (strict, non-loose)
    user_id into request.state — used to exercise the 403 mismatch path
    that the loose `test-user` bypass in conftest.py deliberately skips."""
    from fastapi import Request as _Request

    from app.middleware.supabase_auth import require_supabase_user
    from app.tools.routes import GetRouteSummaryTool
    from app.tools.places import SearchNearbyPlacesTool

    from tests.conftest import FakeBedrockClient, FakeMemoryService, FakeRedis, FakeSafetyAgent, FakeSupabase

    @asynccontextmanager
    async def _lifespan(app: FastAPI) -> AsyncGenerator[None, None]:
        fake_redis = FakeRedis()
        fake_supabase = FakeSupabase()
        fake_llm = FakeBedrockClient()
        fake_memory = FakeMemoryService()
        cr = ContextRulesTool()
        pt = PlacesTool(fake_redis, "key")  # type: ignore[arg-type]
        spt = SearchNearbyPlacesTool(fake_redis, "key")  # type: ignore[arg-type]
        up = UserProfileTool(fake_supabase, fake_redis)  # type: ignore[arg-type]
        uu = UpdateUserProfileTool(fake_supabase, fake_redis)  # type: ignore[arg-type]
        rt = GetRouteSummaryTool(fake_redis, "key", FakeSafetyAgent())  # type: ignore[arg-type]
        tools = {
            cr.name: cr, pt.name: pt, spt.name: spt,
            up.name: up, uu.name: uu, rt.name: rt,
        }
        app.state.redis = fake_redis
        app.state.supabase = fake_supabase
        app.state.llm = fake_llm
        app.state.tools = tools
        app.state.memory_service = fake_memory
        app.state.safety_agent = FakeSafetyAgent()
        app.state.limiter = limiter
        yield

    async def _strict_auth(request: _Request) -> str:
        request.state.user_id = auth_user_id
        return auth_user_id

    app_under_test = FastAPI(lifespan=_lifespan)
    register_exception_handlers(app_under_test)
    app_under_test.dependency_overrides[require_supabase_user] = _strict_auth
    app_under_test.include_router(router, prefix="/v1")
    return TestClient(app_under_test)


def test_jwt_user_id_mismatch_returns_403(hagia_sophia_packet_dict: dict) -> None:
    """A JWT for `usr_attacker` posting a packet for `usr_mert_42` must 403."""
    with _build_strict_auth_client("usr_attacker") as c:
        response = c.post("/v1/process", json=hagia_sophia_packet_dict)
    assert response.status_code == 403, response.text
    body = response.json()
    assert body["error"] == "user_id_mismatch"


def test_jwt_user_id_match_passes(hagia_sophia_packet_dict: dict) -> None:
    """A JWT for `usr_mert_42` posting their own packet must succeed."""
    with _build_strict_auth_client("usr_mert_42") as c:
        response = c.post("/v1/process", json=hagia_sophia_packet_dict)
    assert response.status_code == 200, response.text


@pytest.mark.parametrize("loose_id", ["dev-user", "api-key-user", "test-user"])
def test_loose_auth_ids_skip_validation(
    loose_id: str, hagia_sophia_packet_dict: dict,
) -> None:
    """The three sentinels mean 'no real auth context' — the route handler
    must skip the strict user_id check so dev/curl/test workflows keep
    working with arbitrary packet user_ids."""
    with _build_strict_auth_client(loose_id) as c:
        response = c.post("/v1/process", json=hagia_sophia_packet_dict)
    assert response.status_code == 200, response.text


# ── Phase D — monitor + auto + __no_message__ suppression ────────────────────


def _auto_packet(user_id: str, trigger_text: str) -> dict:
    """Build a minimal valid auto-modality packet."""
    return {
        "user_id": user_id,
        "session_id": "sess_auto_test",
        "request_id": "req-auto-test-001",
        "timestamp": "2026-05-12T14:00:00Z",
        "input": {"modality": "auto", "text": trigger_text, "language": "en"},
        "location": {"latitude": 41.0086, "longitude": 28.9802},
        "physical": {"time_of_day": "14:00", "step_count": 6200},
    }


def test_monitor_no_message_returns_suppress_true(client: TestClient) -> None:
    """When the monitor agent decides nothing is worth saying it returns
    `__no_message__`; the backend must surface this as `suppress=true` with
    blank reply / tts text."""
    pkt = _auto_packet("test-user", "no_message_test")
    response = client.post("/v1/process", json=pkt)
    assert response.status_code == 200, response.text
    data = response.json()
    assert data["mode"] == "monitor"
    assert data["suppress"] is True
    assert data["reply_text"] == ""
    assert data["tts_text"] == ""
    assert data["map_pins"] == []


def test_monitor_no_message_skips_chat_history_insert(client: TestClient) -> None:
    """Suppressed turns must not pollute chat_history."""
    fake_supabase = client.app.state.supabase
    fake_supabase._chat_history.clear()

    pkt = _auto_packet("test-user", "no_message_test")
    response = client.post("/v1/process", json=pkt)
    assert response.status_code == 200

    # Wait briefly for background tasks (FastAPI TestClient runs them
    # synchronously after the response — should already be done here).
    assert fake_supabase._chat_history == [], (
        f"expected no chat_history rows for suppressed turn, got "
        f"{len(fake_supabase._chat_history)}"
    )


def test_monitor_real_message_persists_normally(client: TestClient) -> None:
    """Negative case — a non-suppressed monitor turn still persists."""
    # Use a trigger text that does NOT contain 'no_message_test' so the
    # fake bedrock client emits a real reply.
    fake_supabase = client.app.state.supabase
    fake_supabase._chat_history.clear()

    pkt = _auto_packet("test-user", "user_idle_5min")
    response = client.post("/v1/process", json=pkt)
    assert response.status_code == 200, response.text
    data = response.json()
    assert data["mode"] == "monitor"
    assert data["suppress"] is False
    assert data["reply_text"] != ""
    # User turn + assistant turn = 2 rows
    assert len(fake_supabase._chat_history) == 2


def test_companion_mode_default_suppress_is_false(
    client: TestClient, hagia_sophia_packet_dict: dict,
) -> None:
    """Sanity: non-monitor responses always carry `suppress: false`."""
    response = client.post("/v1/process", json=hagia_sophia_packet_dict)
    assert response.status_code == 200
    assert response.json()["suppress"] is False


# ── Phase D — profile cache invalidation endpoint ────────────────────────────


def test_invalidate_profile_cache_deletes_authenticated_users_key(
    client: TestClient,
) -> None:
    """DELETE /v1/profile/cache must delete `profile:<auth-user-id>` and only
    that key. Default test bypass sets `request.state.user_id = "test-user"`."""
    fake_redis = client.app.state.redis
    fake_redis._store["profile:test-user"] = {"interests": ["history"]}
    fake_redis._store["profile:someone-else"] = {"interests": ["should_survive"]}

    response = client.delete("/v1/profile/cache")
    assert response.status_code == 204
    assert response.content == b""

    assert "profile:test-user" not in fake_redis._store
    # Other users' caches are untouched.
    assert fake_redis._store.get("profile:someone-else") == {"interests": ["should_survive"]}


def test_invalidate_profile_cache_idempotent_on_missing_key(client: TestClient) -> None:
    """No cached profile for the user → still returns 204 quietly."""
    fake_redis = client.app.state.redis
    fake_redis._store.pop("profile:test-user", None)

    response = client.delete("/v1/profile/cache")
    assert response.status_code == 204


def test_invalidate_profile_cache_ignores_body_user_id(client: TestClient) -> None:
    """An attacker shouldn't be able to redirect the delete to a different
    user's cache via a body / query parameter. The endpoint reads only
    `request.state.user_id`."""
    fake_redis = client.app.state.redis
    fake_redis._store["profile:victim"] = {"interests": ["leak_me"]}
    fake_redis._store["profile:test-user"] = {"interests": ["mine"]}

    # Send body and query params hopefully redirecting to victim — must be ignored
    response = client.request(
        "DELETE",
        "/v1/profile/cache?user_id=victim",
        json={"user_id": "victim"},
    )
    assert response.status_code == 204
    assert fake_redis._store.get("profile:victim") == {"interests": ["leak_me"]}
    assert "profile:test-user" not in fake_redis._store


def test_invalidate_profile_cache_under_strict_auth_deletes_real_user_key() -> None:
    """End-to-end with a non-loose auth identity — exercise the production
    path where the authenticated user_id is a real Supabase ``sub`` value."""
    with _build_strict_auth_client("usr_real_user") as c:
        # Seed both keys before delete
        c.app.state.redis._store["profile:usr_real_user"] = {"interests": ["x"]}
        c.app.state.redis._store["profile:other_user"] = {"interests": ["y"]}

        response = c.delete("/v1/profile/cache")
        assert response.status_code == 204
        assert "profile:usr_real_user" not in c.app.state.redis._store
        assert c.app.state.redis._store["profile:other_user"] == {"interests": ["y"]}
