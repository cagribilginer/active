from fastapi import APIRouter, Request
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field

from app.utils import logging as log

router = APIRouter(prefix="/monitor", tags=["monitor"])


class CheckLocationRequest(BaseModel):
    location: tuple[float, float] = Field(description="(latitude, longitude)")
    context: dict = Field(default_factory=dict)


class EvaluateRoutesRequest(BaseModel):
    routes: list[dict] = Field(description="List of route dicts with id, origin, destination, geometry, distance_meters, duration_seconds")


@router.post("/check-location")
async def check_location(body: CheckLocationRequest, request: Request) -> dict:
    monitor = request.app.state.monitor_agent
    try:
        return await monitor.check_current_location_safety(
            location=body.location,
            context=body.context,
        )
    except (ValueError, KeyError) as exc:
        log.API.warning(f"[MONITOR] check-location validation error: {exc}")
        return JSONResponse(status_code=422, content={"error": str(exc)})
    except Exception as exc:
        log.API.error(f"[MONITOR] check-location failed: {exc}")
        return JSONResponse(
            status_code=500,
            content={"error": "internal_error", "message": "Safety check failed"},
        )


@router.post("/evaluate-routes")
async def evaluate_routes(body: EvaluateRoutesRequest, request: Request) -> dict:
    if not body.routes:
        return JSONResponse(status_code=422, content={"error": "routes list must not be empty"})

    monitor = request.app.state.monitor_agent
    try:
        return await monitor.evaluate_route_safety(body.routes)
    except (ValueError, KeyError) as exc:
        log.API.warning(f"[MONITOR] evaluate-routes validation error: {exc}")
        return JSONResponse(status_code=422, content={"error": str(exc)})
    except Exception as exc:
        log.API.error(f"[MONITOR] evaluate-routes failed: {exc}")
        return JSONResponse(
            status_code=500,
            content={"error": "internal_error", "message": "Route evaluation failed"},
        )
