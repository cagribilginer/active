"""
Tests for POST /v1/navigate endpoint.

Covers: happy path, missing routes, auth requirement, response shape.
"""
from collections.abc import AsyncGenerator
from contextlib import asynccontextmanager

import pytest
from fastapi import FastAPI, Request
from fastapi.testclient import TestClient

from app.api.dependencies import limiter
from app.api.v1.navigate import router as navigate_router
from app.middleware.supabase_auth import require_supabase_user
from app.utils.errors import register_exception_handlers
from tests.conftest import FakeRedis, FakeSafetyAgent


class _NavigateClient:
    """Context-manager wrapper that ensures lifespan runs."""

    def __init__(self, redis: FakeRedis | None = None, api_key: str = "test_routes_key") -> None:
        self._redis = redis or FakeRedis()
        self._api_key = api_key
        self._client: TestClient | None = None

    def __enter__(self) -> TestClient:
        fake_redis = self._redis
        fake_safety = FakeSafetyAgent()
        api_key = self._api_key

        @asynccontextmanager
        async def mock_lifespan(app: FastAPI) -> AsyncGenerator[None, None]:
            app.state.redis = fake_redis
            app.state.safety_agent = fake_safety
            app.state.routes_api_key = api_key
            app.state.limiter = limiter
            yield

        async def _bypass_auth(request: Request) -> str:
            request.state.user_id = "test-user"
            return "test-user"

        test_app = FastAPI(lifespan=mock_lifespan)
        register_exception_handlers(test_app)
        test_app.dependency_overrides[require_supabase_user] = _bypass_auth
        test_app.include_router(navigate_router, prefix="/v1")

        self._client = TestClient(test_app).__enter__()
        return self._client

    def __exit__(self, *args) -> None:
        if self._client:
            self._client.__exit__(*args)


# ── Happy path ───────────────────────────────────────────────────────────────


def test_navigate_returns_route_with_safety_score() -> None:
    redis = FakeRedis()
    cached_routes = [
        {"id": "route_0", "encoded_polyline": "abc123polyline", "distance_meters": 1500, "duration_seconds": 1080, "geometry": [[41.008, 28.980], [41.010, 28.970], [41.013, 28.955]], "origin": [41.008, 28.980], "destination": [41.013, 28.955], "type": "urban", "labels": []},
    ]
    redis._store["route:v1:41.008,28.980:41.013,28.955:walk"] = {"routes": cached_routes}

    with _NavigateClient(redis) as client:
        resp = client.post("/v1/navigate", json={
            "origin": [41.008, 28.980],
            "destination_coords": [41.013, 28.955],
            "mode": "walk",
        })

    assert resp.status_code == 200
    data = resp.json()
    assert data["primary_route"]["encoded_polyline"] == "abc123polyline"
    assert data["primary_route"]["safety_score"] == 75
    assert data["primary_route"]["distance_meters"] == 1500
    assert data["primary_route"]["duration_seconds"] == 1080
    assert data["travel_mode"] == "walk"
    assert data["origin"] == [41.008, 28.980]
    assert data["destination"] == [41.013, 28.955]
    assert "processing_time_ms" in data


def test_navigate_transit_mode() -> None:
    redis = FakeRedis()
    cached_routes = [
        {"id": "route_0", "encoded_polyline": "transitpoly", "distance_meters": 5000, "duration_seconds": 600, "geometry": [[41.0, 29.0], [41.1, 29.1]], "origin": [41.0, 29.0], "destination": [41.1, 29.1], "type": "urban", "labels": []},
    ]
    redis._store["route:v1:41.000,29.000:41.100,29.100:transit"] = {"routes": cached_routes}

    with _NavigateClient(redis) as client:
        resp = client.post("/v1/navigate", json={
            "origin": [41.0, 29.0],
            "destination_coords": [41.1, 29.1],
            "mode": "transit",
        })

    assert resp.status_code == 200
    assert resp.json()["travel_mode"] == "transit"


# ── No routes / no API key ───────────────────────────────────────────────────


def test_navigate_no_api_key_returns_503() -> None:
    with _NavigateClient(api_key="") as client:
        resp = client.post("/v1/navigate", json={
            "origin": [0.0, 0.0],
            "destination_coords": [0.1, 0.1],
            "mode": "walk",
        })

    assert resp.status_code == 503
    assert resp.json()["error"] == "service_unavailable"


def test_navigate_no_routes_returns_404() -> None:
    redis = FakeRedis()
    redis._store["route:v1:0.000,0.000:0.100,0.100:walk"] = {"routes": []}

    with _NavigateClient(redis) as client:
        resp = client.post("/v1/navigate", json={
            "origin": [0.0, 0.0],
            "destination_coords": [0.1, 0.1],
            "mode": "walk",
        })

    assert resp.status_code == 404
    assert resp.json()["error"] == "no_routes_found"


# ── Validation errors ────────────────────────────────────────────────────────


def test_navigate_missing_destination_returns_422() -> None:
    with _NavigateClient() as client:
        resp = client.post("/v1/navigate", json={
            "origin": [41.0, 28.9],
        })
    assert resp.status_code == 422


def test_navigate_missing_origin_returns_422() -> None:
    with _NavigateClient() as client:
        resp = client.post("/v1/navigate", json={
            "destination_coords": [41.1, 29.0],
        })
    assert resp.status_code == 422


def test_navigate_invalid_mode_returns_422() -> None:
    with _NavigateClient() as client:
        resp = client.post("/v1/navigate", json={
            "origin": [41.0, 28.9],
            "destination_coords": [41.1, 29.0],
            "mode": "helicopter",
        })
    assert resp.status_code == 422


# ── Auth required ────────────────────────────────────────────────────────────


def test_navigate_requires_auth() -> None:
    """Without the auth bypass, the endpoint should reject unauthenticated requests."""
    fake_redis = FakeRedis()

    @asynccontextmanager
    async def mock_lifespan(app: FastAPI) -> AsyncGenerator[None, None]:
        app.state.redis = fake_redis
        app.state.safety_agent = FakeSafetyAgent()
        app.state.routes_api_key = "test_key"
        app.state.limiter = limiter
        yield

    test_app = FastAPI(lifespan=mock_lifespan)
    register_exception_handlers(test_app)
    test_app.include_router(navigate_router, prefix="/v1")

    with TestClient(test_app) as client:
        resp = client.post("/v1/navigate", json={
            "origin": [41.0, 28.9],
            "destination_coords": [41.1, 29.0],
            "mode": "walk",
        })
    assert resp.status_code == 401


# ── Response shape ───────────────────────────────────────────────────────────


def test_navigate_response_includes_destination_name() -> None:
    redis = FakeRedis()
    cached_routes = [
        {"id": "route_0", "encoded_polyline": "poly", "distance_meters": 800, "duration_seconds": 600, "geometry": [[41.0, 28.9], [41.01, 28.95]], "origin": [41.0, 28.9], "destination": [41.01, 28.95], "type": "urban", "labels": []},
    ]
    redis._store["route:v1:41.000,28.900:41.010,28.950:walk"] = {"routes": cached_routes}

    with _NavigateClient(redis) as client:
        resp = client.post("/v1/navigate", json={
            "origin": [41.0, 28.9],
            "destination_coords": [41.01, 28.95],
            "destination_name": "Grand Bazaar",
            "mode": "walk",
        })

    assert resp.status_code == 200
    assert resp.json()["destination_name"] == "Grand Bazaar"
