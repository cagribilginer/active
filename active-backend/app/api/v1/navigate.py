import time
from typing import Literal

from fastapi import APIRouter, Depends, Request
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field

from app.api.dependencies import limiter
from app.middleware.supabase_auth import require_supabase_user
from app.models.agent_response import RouteData, RouteSegment
from app.services.route_navigation import get_safe_routes
from app.utils import logging as log

router = APIRouter(prefix="/navigate", tags=["navigate"])


class NavigateRequest(BaseModel):
    origin: tuple[float, float] = Field(description="(latitude, longitude) of the starting point")
    destination_coords: tuple[float, float] = Field(description="(latitude, longitude) of the destination")
    destination_name: str = ""
    mode: Literal["walk", "transit", "drive"] = "walk"
    time_of_day: str | None = Field(
        default=None,
        description="Optional local time as HH:MM (24h). When provided, the SafetyAgent factors day/night into the score.",
    )


class NavigateResponse(BaseModel):
    primary_route: RouteSegment
    alternatives: list[RouteSegment] = []
    origin: tuple[float, float]
    destination: tuple[float, float]
    destination_name: str = ""
    travel_mode: str
    processing_time_ms: int


@router.post(
    "",
    response_model=NavigateResponse,
    dependencies=[Depends(require_supabase_user)],
)
@limiter.limit("30/minute")
async def navigate(body: NavigateRequest, request: Request) -> NavigateResponse | JSONResponse:
    start_ms = time.monotonic()

    redis = request.app.state.redis
    safety_agent = request.app.state.safety_agent
    api_key: str = getattr(request.app.state, "routes_api_key", "")

    if not api_key:
        return JSONResponse(
            status_code=503,
            content={"error": "service_unavailable", "detail": "Route service is not configured."},
        )

    try:
        result = await get_safe_routes(
            origin=body.origin,
            destination=body.destination_coords,
            mode=body.mode,
            api_key=api_key,
            redis=redis,
            safety_agent=safety_agent,
            time_of_day=body.time_of_day,
        )
    except Exception as exc:
        processing_time_ms = int((time.monotonic() - start_ms) * 1000)
        log.API.error(f"POST /v1/navigate FAILED time={processing_time_ms}ms: {exc}")
        return JSONResponse(
            status_code=500,
            content={"error": "internal_error", "message": "Route computation failed."},
        )

    if result["primary_route"] is None:
        return JSONResponse(
            status_code=404,
            content={"error": "no_routes_found", "detail": "Could not find routes for this origin/destination."},
        )

    primary = RouteSegment(**result["primary_route"])
    alternatives = [RouteSegment(**alt) for alt in result.get("alternatives", [])]

    processing_time_ms = int((time.monotonic() - start_ms) * 1000)
    log.API.info(f"POST /v1/navigate mode={body.mode} time={processing_time_ms}ms")

    return NavigateResponse(
        primary_route=primary,
        alternatives=alternatives,
        origin=body.origin,
        destination=body.destination_coords,
        destination_name=body.destination_name,
        travel_mode=body.mode,
        processing_time_ms=processing_time_ms,
    )
