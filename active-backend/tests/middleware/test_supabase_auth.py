"""
Tests for app/middleware/supabase_auth.py — require_supabase_user dependency.

Coverage:
  - valid JWT → 200, correct user_id returned
  - missing Authorization header (with secrets configured) → 401
  - structurally invalid token → 401
  - expired token → 401 with error="token_expired"
  - wrong audience → 401
  - valid API-key fallback (migration path) → 200
  - invalid API-key → 401
  - dev/test mode (no secrets configured, no header) → 200
"""
from __future__ import annotations

import time
from unittest.mock import MagicMock

import jwt
import pytest
from fastapi import Depends, FastAPI
from httpx import ASGITransport, AsyncClient

import app.middleware.supabase_auth as auth_module
from app.middleware.supabase_auth import require_supabase_user

_TEST_SECRET = "test-supabase-jwt-secret-32-bytes!!"
_TEST_USER_ID = "user-uuid-abc-123"
_TEST_API_KEY = "static-test-api-key"


# ── Helpers ────────────────────────────────────────────────────────────────────

def _make_settings(*, jwt_secret: str = _TEST_SECRET, api_key: str = "", supabase_url: str = "") -> MagicMock:
    s = MagicMock()
    s.SUPABASE_JWT_SECRET = jwt_secret
    s.SUPABASE_URL = supabase_url
    s.API_KEY = api_key
    return s


def _valid_token(
    secret: str = _TEST_SECRET,
    user_id: str = _TEST_USER_ID,
    aud: str | list[str] = "authenticated",
    exp_offset: int = 3600,
) -> str:
    now = int(time.time())
    payload = {
        "sub": user_id,
        "aud": aud,
        "iat": now,
        "exp": now + exp_offset,
    }
    return jwt.encode(payload, secret, algorithm="HS256")


def _make_app() -> FastAPI:
    """Minimal FastAPI app with the dependency mounted on one protected route."""
    app = FastAPI()

    @app.get("/protected")
    async def protected(user_id: str = Depends(require_supabase_user)) -> dict:
        return {"user_id": user_id}

    @app.get("/health")
    async def health() -> dict:
        return {"status": "ok"}

    return app


# ── Fixtures ───────────────────────────────────────────────────────────────────

@pytest.fixture
def patch_settings(monkeypatch):
    """Return a helper that patches get_settings in the auth module."""
    def _apply(*, jwt_secret: str = _TEST_SECRET, api_key: str = "", supabase_url: str = "") -> None:
        monkeypatch.setattr(
            auth_module,
            "get_settings",
            lambda: _make_settings(jwt_secret=jwt_secret, api_key=api_key, supabase_url=supabase_url),
        )
    return _apply


# ── Tests ──────────────────────────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_valid_jwt_accepted(patch_settings) -> None:
    patch_settings()
    token = _valid_token()
    async with AsyncClient(transport=ASGITransport(app=_make_app()), base_url="http://test") as client:
        resp = await client.get("/protected", headers={"Authorization": f"Bearer {token}"})
    assert resp.status_code == 200
    assert resp.json()["user_id"] == _TEST_USER_ID


@pytest.mark.asyncio
async def test_missing_auth_header_rejects_when_secrets_set(patch_settings) -> None:
    patch_settings()  # jwt_secret configured, no header → should reject
    async with AsyncClient(transport=ASGITransport(app=_make_app()), base_url="http://test") as client:
        resp = await client.get("/protected")
    assert resp.status_code == 401


@pytest.mark.asyncio
async def test_invalid_token_rejects(patch_settings) -> None:
    patch_settings()
    async with AsyncClient(transport=ASGITransport(app=_make_app()), base_url="http://test") as client:
        resp = await client.get("/protected", headers={"Authorization": "Bearer not.a.valid.jwt"})
    assert resp.status_code == 401
    assert resp.json()["detail"]["error"] == "invalid_token"


@pytest.mark.asyncio
async def test_expired_token_rejects(patch_settings) -> None:
    patch_settings()
    token = _valid_token(exp_offset=-60)  # expired 60 s ago
    async with AsyncClient(transport=ASGITransport(app=_make_app()), base_url="http://test") as client:
        resp = await client.get("/protected", headers={"Authorization": f"Bearer {token}"})
    assert resp.status_code == 401
    assert resp.json()["detail"]["error"] == "token_expired"


@pytest.mark.asyncio
async def test_wrong_audience_rejects(patch_settings) -> None:
    patch_settings()
    token = _valid_token(aud="service-role")  # wrong audience
    async with AsyncClient(transport=ASGITransport(app=_make_app()), base_url="http://test") as client:
        resp = await client.get("/protected", headers={"Authorization": f"Bearer {token}"})
    assert resp.status_code == 401
    assert resp.json()["detail"]["error"] == "invalid_token"


@pytest.mark.asyncio
async def test_api_key_fallback_accepted(patch_settings) -> None:
    # jwt_secret empty → JWT path not available; API key configured and correct → accept
    patch_settings(jwt_secret="", api_key=_TEST_API_KEY)
    async with AsyncClient(transport=ASGITransport(app=_make_app()), base_url="http://test") as client:
        resp = await client.get("/protected", headers={"X-API-Key": _TEST_API_KEY})
    assert resp.status_code == 200


@pytest.mark.asyncio
async def test_invalid_api_key_rejects(patch_settings) -> None:
    patch_settings(jwt_secret="", api_key=_TEST_API_KEY)
    async with AsyncClient(transport=ASGITransport(app=_make_app()), base_url="http://test") as client:
        resp = await client.get("/protected", headers={"X-API-Key": "wrong-key"})
    assert resp.status_code == 401
    assert resp.json()["detail"]["error"] == "unauthorized"


@pytest.mark.asyncio
async def test_dev_mode_no_secrets_allows_all(patch_settings) -> None:
    # No jwt_secret, no api_key, no headers → dev mode → allow
    patch_settings(jwt_secret="", api_key="")
    async with AsyncClient(transport=ASGITransport(app=_make_app()), base_url="http://test") as client:
        resp = await client.get("/protected")
    assert resp.status_code == 200
    assert resp.json()["user_id"] == "dev-user"


@pytest.mark.asyncio
async def test_health_route_unprotected() -> None:
    """Sanity check: /health has no dependency so it never calls require_supabase_user."""
    async with AsyncClient(transport=ASGITransport(app=_make_app()), base_url="http://test") as client:
        resp = await client.get("/health")
    assert resp.status_code == 200


# ── Phase D — API-key path must NOT trust body.user_id ───────────────────────


def _make_post_app() -> FastAPI:
    """POST-accepting app with the auth dependency mounted."""
    app = FastAPI()

    @app.post("/echo-uid")
    async def echo_uid(user_id: str = Depends(require_supabase_user)) -> dict:
        return {"user_id": user_id}

    return app


@pytest.mark.asyncio
async def test_api_key_path_ignores_body_user_id(patch_settings) -> None:
    """Sending a valid X-API-Key with a body that claims `user_id=evil-id`
    must resolve to the static `api-key-user` identity. The body field is
    never consulted for identity binding under the legacy API-key path."""
    patch_settings(jwt_secret="", api_key=_TEST_API_KEY)

    async with AsyncClient(transport=ASGITransport(app=_make_post_app()), base_url="http://test") as client:
        resp = await client.post(
            "/echo-uid",
            headers={"X-API-Key": _TEST_API_KEY},
            json={"user_id": "evil-id", "session_id": "s", "request_id": "r"},
        )

    assert resp.status_code == 200
    assert resp.json()["user_id"] == "api-key-user"


@pytest.mark.asyncio
async def test_api_key_path_with_empty_body_still_static_uid(patch_settings) -> None:
    """No body / unreadable JSON body → still resolve to 'api-key-user'."""
    patch_settings(jwt_secret="", api_key=_TEST_API_KEY)

    async with AsyncClient(transport=ASGITransport(app=_make_post_app()), base_url="http://test") as client:
        # Empty body — request.json() will fail; auth must still resolve.
        resp = await client.post(
            "/echo-uid",
            headers={"X-API-Key": _TEST_API_KEY, "Content-Type": "application/json"},
            content=b"",
        )

    assert resp.status_code == 200
    assert resp.json()["user_id"] == "api-key-user"
