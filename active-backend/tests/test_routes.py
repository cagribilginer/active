"""
Integration tests for POST /v1/process and GET /v1/health.

Uses FastAPI TestClient with a mock lifespan (see conftest.py) so no real
API keys or external services are needed.
"""
import pytest
from fastapi.testclient import TestClient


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
