"""
Tests for GET /healthz — the unauthenticated liveness endpoint.
"""
from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.main import _VERSION, healthz


def test_healthz_returns_ok() -> None:
    mini = FastAPI()
    mini.get("/healthz")(healthz)

    with TestClient(mini) as client:
        resp = client.get("/healthz")

    assert resp.status_code == 200
    data = resp.json()
    assert data["status"] == "ok"
    assert "version" in data
    assert data["version"] == _VERSION


def test_healthz_no_auth_required() -> None:
    """Sending no headers at all must still return 200."""
    mini = FastAPI()
    mini.get("/healthz")(healthz)

    with TestClient(mini) as client:
        resp = client.get("/healthz")

    assert resp.status_code == 200
