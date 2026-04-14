import time

from fastapi import APIRouter, BackgroundTasks, Depends, Request
from fastapi.responses import JSONResponse

from app.agent.mode_classifier import classify_mode
from app.agent.prompts import build_context_dict, build_system_prompt
from app.api.dependencies import limiter, verify_api_key
from app.models.agent_response import AgentResponse
from app.models.context_packet import ContextPacket
from app.services.side_effects import (
    persist_conversation_turn,
    precache_mentioned_places,
    update_profile_from_conversation,
)
from app.utils import logging as log

router = APIRouter()

_MAX_PAYLOAD_BYTES = 100 * 1024   # 100 KB
_MAX_HISTORY_TURNS = 50
_TRIM_HISTORY_TO = 20
_MAX_TEXT_CHARS = 2000


@router.post(
    "/process",
    response_model=AgentResponse,
    dependencies=[Depends(verify_api_key)],
)
@limiter.limit("30/minute")
async def process_request(
    packet: ContextPacket,
    background_tasks: BackgroundTasks,
    request: Request,
) -> AgentResponse | JSONResponse:
    start_ms = time.monotonic()

    # ── Request size guard ────────────────────────────────────────────────────
    try:
        content_length = int(request.headers.get("content-length", "0"))
    except ValueError:
        content_length = 0
    if content_length > _MAX_PAYLOAD_BYTES:
        return JSONResponse(
            status_code=413,
            content={"error": "payload_too_large", "detail": "Request body must not exceed 100KB"},
        )

    # ── Input sanitisation ────────────────────────────────────────────────────
    if len(packet.history) > _MAX_HISTORY_TURNS:
        log.API.warning(
            f"Trimming history from {len(packet.history)} to {_TRIM_HISTORY_TO} turns "
            f"for user={packet.user_id}"
        )
        packet = packet.model_copy(update={"history": packet.history[-_TRIM_HISTORY_TO:]})

    if len(packet.input.text) > _MAX_TEXT_CHARS:
        log.API.warning(
            f"Truncating input text from {len(packet.input.text)} to {_MAX_TEXT_CHARS} chars "
            f"for user={packet.user_id}"
        )
        packet = packet.model_copy(
            update={"input": packet.input.model_copy(update={"text": packet.input.text[:_MAX_TEXT_CHARS]})}
        )

    try:
        # 1. Evaluate context rules (pre-agent call for prompt building)
        context_rules_tool = request.app.state.tools["evaluate_context_rules"]
        context_rules_output = await context_rules_tool.execute({
            "step_count": packet.physical.step_count,
            "time_of_day": packet.physical.time_of_day,
            "weather_condition": packet.physical.weather.condition if packet.physical.weather else None,
            "temperature_c": packet.physical.weather.temperature_c if packet.physical.weather else None,
            "latitude": packet.location.latitude,
            "longitude": packet.location.longitude,
        })

        # 2. Classify mode
        mode = classify_mode(packet)

        # 3. Build system prompt
        context = build_context_dict(packet, context_rules_output)
        system_prompt = build_system_prompt(mode, context)

        # 4. Run agent — returns (AgentResponse, tool_results)
        agent_runner = request.app.state.agent_runner
        raw_response, tool_results = await agent_runner.run(packet, mode, system_prompt)

        # 5. Fill in processing time
        processing_time_ms = int((time.monotonic() - start_ms) * 1000)
        response = AgentResponse(
            request_id=raw_response.request_id,
            mode=raw_response.mode,
            reply_text=raw_response.reply_text,
            tts_text=raw_response.tts_text,
            ar_overlays=raw_response.ar_overlays,
            processing_time_ms=processing_time_ms,
            timestamp=raw_response.timestamp,
        )

        log.API.info(
            f"POST /v1/process user={packet.user_id} mode={mode} time={processing_time_ms}ms"
        )

        # 6. Schedule post-response side effects (run after response is sent)
        supabase = request.app.state.supabase
        places_tool = request.app.state.tools.get("get_place_details")

        background_tasks.add_task(persist_conversation_turn, supabase, packet, response)
        background_tasks.add_task(
            update_profile_from_conversation, supabase, packet.user_id, tool_results
        )
        if places_tool is not None:
            background_tasks.add_task(precache_mentioned_places, places_tool, response.reply_text)

        return response

    except Exception as exc:
        processing_time_ms = int((time.monotonic() - start_ms) * 1000)
        log.API.error(
            f"POST /v1/process user={packet.user_id} FAILED time={processing_time_ms}ms: {exc}"
        )
        return JSONResponse(
            status_code=500,
            content={
                "error": "internal_error",
                "request_id": packet.request_id,
                "message": "An internal error occurred. Please try again.",
            },
        )


@router.get("/health")
async def health_check(request: Request) -> dict:
    redis_ok = False
    try:
        redis_client = request.app.state.redis
        if redis_client._client is not None:
            await redis_client._client.ping()
            redis_ok = True
    except Exception:
        redis_ok = False

    return {"status": "ok", "redis": redis_ok}
