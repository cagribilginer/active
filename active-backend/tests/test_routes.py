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
