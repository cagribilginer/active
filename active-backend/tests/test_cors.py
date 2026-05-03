"""
Tests for CORS lockdown (app/main.py — _cors_origins helper).

Verifies that:
  - Dev mode (ENVIRONMENT=dev) → wildcard origins, no credentials
  - No domain configured (empty BACKEND_PUBLIC_DOMAIN) → permissive even in prod
  - Production mode with domain → restricted to https://<domain>
  - Unknown origin in production does NOT receive Access-Control-Allow-Origin header
  - Known origin in production DOES receive the header
"""
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.testclient import TestClient

from app.main import _cors_origins


# ── Unit tests for _cors_origins ──────────────────────────────────────────────

def test_dev_mode_is_permissive() -> None:
    origins, credentials = _cors_origins("dev", "api.example.com")
    assert origins == ["*"]
    assert credentials is False


def test_no_domain_is_permissive_regardless_of_environment() -> None:
    origins, credentials = _cors_origins("production", "")
    assert origins == ["*"]
    assert credentials is False


def test_production_with_domain_restricts_origin() -> None:
    origins, credentials = _cors_origins("production", "api.example.com")
    assert "https://api.example.com" in origins
    assert credentials is True
    # Wildcards must not appear when a domain is set
    assert "*" not in origins


def test_production_includes_localhost_for_tooling() -> None:
    origins, credentials = _cors_origins("production", "api.example.com")
    assert any("localhost" in o for o in origins)


# ── Integration tests: CORS headers on a real (mini) app ──────────────────────

def _make_cors_app(origins: list[str], credentials: bool) -> TestClient:
    mini = FastAPI()
    mini.add_middleware(
        CORSMiddleware,
        allow_origins=origins,
        allow_credentials=credentials,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    @mini.get("/test")
    async def _route() -> dict:
        return {"ok": True}

    return TestClient(mini)


def test_forbidden_origin_gets_no_allow_header_in_production() -> None:
    origins, credentials = _cors_origins("production", "api.example.com")
    client = _make_cors_app(origins, credentials)
    resp = client.get("/test", headers={"Origin": "https://evil.com"})
    assert resp.status_code == 200  # non-preflight requests still succeed
    # But the CORS header must not echo the forbidden origin
    acao = resp.headers.get("access-control-allow-origin", "")
    assert acao != "https://evil.com"


def test_known_origin_gets_allow_header_in_production() -> None:
    origins, credentials = _cors_origins("production", "api.example.com")
    client = _make_cors_app(origins, credentials)
    resp = client.get("/test", headers={"Origin": "https://api.example.com"})
    assert resp.status_code == 200
    assert resp.headers.get("access-control-allow-origin") == "https://api.example.com"


def test_dev_mode_allows_any_origin() -> None:
    origins, credentials = _cors_origins("dev", "")
    client = _make_cors_app(origins, credentials)
    resp = client.get("/test", headers={"Origin": "https://anything.example.com"})
    assert resp.status_code == 200
    assert resp.headers.get("access-control-allow-origin") == "*"
