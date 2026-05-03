"""
Tests for rate limiting on agent routes.

Verifies that:
  - _user_id_key reads request.state.user_id (not the request body)
  - The 31st request from the same user within a minute returns 429
"""
import uuid

from fastapi import Depends, FastAPI, Request
from fastapi.responses import JSONResponse
from fastapi.testclient import TestClient
from slowapi.errors import RateLimitExceeded
import pytest

from app.api.dependencies import _user_id_key, limiter


# ── Unit test: key function reads request.state.user_id ───────────────────────

def test_user_id_key_reads_state() -> None:
    from unittest.mock import MagicMock

    request = MagicMock()
    request.state.user_id = "jwt-verified-user"
    key = _user_id_key(request)
    assert key == "jwt-verified-user"


def test_user_id_key_falls_back_to_ip_when_state_absent() -> None:
    from unittest.mock import MagicMock
    from starlette.datastructures import State

    request = MagicMock()
    request.state = State()  # empty state — no user_id attribute
    request.client.host = "127.0.0.1"
    request.headers = {}
    key = _user_id_key(request)
    assert isinstance(key, str)
    assert len(key) > 0


# ── Integration test: 31st request → 429 ─────────────────────────────────────

@pytest.fixture()
def rate_limit_client():
    """
    Minimal FastAPI app with a single rate-limited endpoint.

    Uses a unique user_id per fixture instance so counter state in the
    module-level `limiter` singleton does not bleed between tests.
    """
    test_uid = f"rl-{uuid.uuid4().hex[:12]}"

    async def _fake_auth(request: Request) -> str:
        request.state.user_id = test_uid
        return test_uid

    mini = FastAPI()
    mini.state.limiter = limiter

    async def _rate_limit_handler(req: Request, exc: RateLimitExceeded) -> JSONResponse:
        return JSONResponse(status_code=429, content={"error": "rate_limited"})

    mini.add_exception_handler(RateLimitExceeded, _rate_limit_handler)

    @mini.get("/ping")
    @limiter.limit("30/minute")
    async def _ping(request: Request, _uid: str = Depends(_fake_auth)) -> dict:
        return {"pong": True}

    with TestClient(mini) as client:
        yield client


def test_30_requests_succeed(rate_limit_client: TestClient) -> None:
    for _ in range(30):
        resp = rate_limit_client.get("/ping")
        assert resp.status_code == 200


def test_31st_request_returns_429(rate_limit_client: TestClient) -> None:
    for _ in range(30):
        rate_limit_client.get("/ping")
    resp = rate_limit_client.get("/ping")
    assert resp.status_code == 429
    assert resp.json()["error"] == "rate_limited"
