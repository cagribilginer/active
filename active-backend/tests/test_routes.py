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

from app.agent.runner import AgentRunner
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
    """
    from unittest.mock import AsyncMock, MagicMock

    from app.api.dependencies import verify_api_key
    from app.config import Settings

    # Patch get_settings to return a settings object with a non-empty API_KEY
    import app.api.dependencies as deps_module
    original_get_settings = deps_module.get_settings

    mock_settings = MagicMock(spec=Settings)
    mock_settings.API_KEY = "real-secret-key"
    deps_module.get_settings = lambda: mock_settings  # type: ignore[assignment]

    try:
        # Build minimal test app — NO dependency override so auth runs for real
        @asynccontextmanager
        async def _lifespan(app: FastAPI) -> AsyncGenerator[None, None]:
            from tests.conftest import FakeGeminiClient, FakeRedis, FakeSupabase

            fake_redis = FakeRedis()
            fake_supabase = FakeSupabase()
            fake_gemini = FakeGeminiClient()
            cr = ContextRulesTool()
            pt = PlacesTool(fake_redis, "key")  # type: ignore[arg-type]
            up = UserProfileTool(fake_supabase)  # type: ignore[arg-type]
            uu = UpdateUserProfileTool(fake_supabase)  # type: ignore[arg-type]
            tools = {cr.name: cr, pt.name: pt, up.name: up, uu.name: uu}
            app.state.redis = fake_redis
            app.state.supabase = fake_supabase
            app.state.gemini = fake_gemini
            app.state.tools = tools
            app.state.agent_runner = AgentRunner(fake_gemini, tools)  # type: ignore[arg-type]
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
        deps_module.get_settings = original_get_settings  # type: ignore[assignment]
