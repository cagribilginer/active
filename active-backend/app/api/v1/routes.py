import asyncio
import datetime
import time
from collections.abc import AsyncGenerator

from fastapi import APIRouter, BackgroundTasks, Depends, Request, Response
from fastapi.responses import JSONResponse, StreamingResponse

from app.agent.graph import active_graph
from app.agent.mode_classifier import classify_mode
from app.agent.streaming_nodes import companion_stream, info_stream
from app.api.dependencies import limiter
from app.services.geocoding import reverse_geocode
from app.middleware.supabase_auth import require_supabase_user
from app.models.agent_response import AgentResponse, RouteData, RouteIntent
from app.models.context_packet import ContextPacket
from app.models.streaming import sse_frame
from app.services.side_effects import (
    persist_conversation_turn,
    precache_mentioned_places,
    update_profile_from_conversation,
)
from app.utils import logging as log
from app.utils.logging import set_log_context, set_log_duration

router = APIRouter()

_MAX_PAYLOAD_BYTES = 100 * 1024   # 100 KB
_MAX_HISTORY_TURNS = 50
_TRIM_HISTORY_TO = 20
_MAX_TEXT_CHARS = 2000

# Phase D — authenticated identity sentinels that signal "no real user
# context" (dev mode, legacy API-key shared-secret, test bypass). Requests
# with one of these as `request.state.user_id` skip the strict packet
# user_id check; everything else (i.e. real JWT-derived sub claims) must
# match `packet.user_id` exactly or we return 403.
_LOOSE_AUTH_IDS: frozenset[str] = frozenset({"dev-user", "api-key-user", "test-user"})


async def _store_session_memory(memory_service: object, packet: ContextPacket, reply_text: str) -> None:
    summary = f"User: {packet.input.text[:200]} | Assistant: {reply_text[:400]}"
    await memory_service.store_session_memory(  # type: ignore[attr-defined]
        user_id=packet.user_id,
        session_id=packet.session_id,
        summary=summary,
    )


def _check_identity(packet: ContextPacket, request: Request) -> JSONResponse | None:
    auth_user_id: str = (getattr(request.state, "user_id", "") or "").strip()
    if (
        auth_user_id
        and auth_user_id not in _LOOSE_AUTH_IDS
        and auth_user_id != packet.user_id
    ):
        log.API.warning(
            f"[AUTH] user_id mismatch: auth={auth_user_id!r} packet={packet.user_id!r} "
            f"request_id={packet.request_id} session_id={packet.session_id}"
        )
        return JSONResponse(
            status_code=403,
            content={
                "error": "user_id_mismatch",
                "detail": "Authenticated identity does not match packet.user_id",
            },
        )
    return None


def _check_payload_size(request: Request) -> JSONResponse | None:
    try:
        content_length = int(request.headers.get("content-length", "0"))
    except ValueError:
        content_length = 0
    if content_length > _MAX_PAYLOAD_BYTES:
        return JSONResponse(
            status_code=413,
            content={"error": "payload_too_large", "detail": "Request body must not exceed 100KB"},
        )
    return None


def _sanitize_packet(packet: ContextPacket) -> ContextPacket:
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
    return packet


async def _gather_pre_graph(request: Request, packet: ContextPacket) -> tuple[dict, str, object | None]:
    context_rules_tool = request.app.state.tools["evaluate_context_rules"]
    supabase = request.app.state.supabase
    redis = request.app.state.redis
    context_rules_coro = context_rules_tool.execute({
        "step_count": packet.physical.step_count,
        "time_of_day": packet.physical.time_of_day,
        "weather_condition": packet.physical.weather.condition if packet.physical.weather else None,
        "temperature_c": packet.physical.weather.temperature_c if packet.physical.weather else None,
        "latitude": packet.location.latitude,
        "longitude": packet.location.longitude,
    })
    geocode_coro = reverse_geocode(packet.location.latitude, packet.location.longitude)
    profile_coro = supabase.get_user_profile_cached(packet.user_id, redis)
    context_rules_output, location_name, user_profile_result = await asyncio.gather(
        context_rules_coro, geocode_coro, profile_coro, return_exceptions=True
    )
    if isinstance(context_rules_output, BaseException):
        raise context_rules_output
    if isinstance(location_name, BaseException):
        log.API.warning(f"reverse_geocode failed: {location_name}")
        location_name = ""
    if isinstance(user_profile_result, BaseException):
        log.API.warning(f"profile fetch failed: {user_profile_result}")
        user_profile = None
    else:
        user_profile = user_profile_result
    return context_rules_output, location_name, user_profile


def _initial_graph_state(
    request: Request,
    packet: ContextPacket,
    context_rules_output: dict,
    location_name: str,
    user_profile: object | None,
    *,
    mode: str = "",
) -> dict:
    return {
        "packet": packet,
        "llm": request.app.state.llm,
        "tools": request.app.state.tools,
        "memory_service": request.app.state.memory_service,
        "safety_agent": request.app.state.safety_agent,
        "context_rules_output": context_rules_output,
        "location_name": location_name,
        "user_profile": user_profile,
        "mode": mode,
        "memory_context": "none",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "voice": None,
        "performance_prompt": None,
        "suppress": False,
        "map_pins": [],
        "route_data": None,
        "route_intent": None,
    }


def _agent_response_from_state(
    packet: ContextPacket,
    final_state: dict,
    start_ms: float,
) -> AgentResponse:
    processing_time_ms = int((time.monotonic() - start_ms) * 1000)
    route_data_raw = final_state.get("route_data")
    route_intent_raw = final_state.get("route_intent")
    return AgentResponse(
        request_id=packet.request_id,
        mode=final_state["mode"],  # type: ignore[arg-type]
        reply_text=final_state["reply_text"],
        tts_text=final_state["tts_text"],
        voice=final_state.get("voice"),
        performance_prompt=final_state.get("performance_prompt"),
        suppress=bool(final_state.get("suppress", False)),
        map_pins=final_state.get("map_pins", []),
        route_data=RouteData(**route_data_raw) if route_data_raw else None,
        route_intent=RouteIntent(**route_intent_raw) if route_intent_raw else None,
        processing_time_ms=processing_time_ms,
        timestamp=datetime.datetime.now(datetime.timezone.utc).isoformat(),
    )


def _add_post_response_side_effects(
    background_tasks: BackgroundTasks,
    request: Request,
    packet: ContextPacket,
    response: AgentResponse,
    tool_results: list[dict],
) -> None:
    supabase = request.app.state.supabase
    places_tool = request.app.state.tools.get("get_place_details")
    memory_service = request.app.state.memory_service
    if not response.suppress:
        background_tasks.add_task(persist_conversation_turn, supabase, packet, response)
        background_tasks.add_task(_store_session_memory, memory_service, packet, response.reply_text)
    background_tasks.add_task(update_profile_from_conversation, supabase, packet.user_id, tool_results)
    if places_tool is not None and response.reply_text:
        background_tasks.add_task(precache_mentioned_places, places_tool, response.reply_text)


@router.post(
    "/process",
    response_model=AgentResponse,
    dependencies=[Depends(require_supabase_user)],
)
@limiter.limit("30/minute")
async def process_request(
    packet: ContextPacket,
    background_tasks: BackgroundTasks,
    request: Request,
) -> AgentResponse | JSONResponse:
    start_ms = time.monotonic()
    set_log_context(
        request_id=packet.request_id,
        user_id=getattr(request.state, "user_id", ""),
        endpoint="/v1/process",
    )

    # ── Request size guard ────────────────────────────────────────────────────
    payload_error = _check_payload_size(request)
    if payload_error is not None:
        return payload_error

    # ── Identity binding (Phase D) ────────────────────────────────────────────
    # The auth dependency wrote a verified id into `request.state.user_id`.
    # Reject any packet whose body-claimed `user_id` disagrees — that's
    # either a bug or a deliberate attempt to splice another user's memory
    # / profile / chat history into this request.
    identity_error = _check_identity(packet, request)
    if identity_error is not None:
        return identity_error

    # ── Input sanitisation ────────────────────────────────────────────────────
    packet = _sanitize_packet(packet)

    # ── Session lock ──────────────────────────────────────────────────────────
    redis = request.app.state.redis
    lock_key = f"lock:session:{packet.session_id}"
    acquired = await redis.acquire_lock(lock_key, ttl_seconds=30)
    if not acquired:
        return JSONResponse(
            status_code=503,
            content={"error": "session_busy", "detail": "A request is already being processed for this session"},
            headers={"Retry-After": "1"},
        )

    try:
        # ── Pre-graph: context rules + geocode + profile (parallel) ──────────
        context_rules_output, location_name, user_profile = await _gather_pre_graph(
            request, packet
        )

        # ── Graph invocation ──────────────────────────────────────────────────
        final_state = await active_graph.ainvoke(
            _initial_graph_state(
                request, packet, context_rules_output, location_name, user_profile
            )
        )

        # ── Assemble response ─────────────────────────────────────────────────
        response = _agent_response_from_state(packet, final_state, start_ms)

        set_log_duration(response.processing_time_ms)
        log.API.info(
            f"POST /v1/process user={packet.user_id} mode={response.mode} "
            f"time={response.processing_time_ms}ms"
        )

        # ── Post-response side effects ────────────────────────────────────────
        _add_post_response_side_effects(
            background_tasks, request, packet, response, final_state["tool_results"]
        )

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

    finally:
        await redis.release_lock(lock_key)


@router.post(
    "/process/stream",
    response_model=None,
    dependencies=[Depends(require_supabase_user)],
)
@limiter.limit("30/minute")
async def process_request_stream(
    packet: ContextPacket,
    background_tasks: BackgroundTasks,
    request: Request,
) -> StreamingResponse | JSONResponse:
    start_ms = time.monotonic()
    set_log_context(
        request_id=packet.request_id,
        user_id=getattr(request.state, "user_id", ""),
        endpoint="/v1/process/stream",
    )

    payload_error = _check_payload_size(request)
    if payload_error is not None:
        return payload_error

    identity_error = _check_identity(packet, request)
    if identity_error is not None:
        return identity_error

    packet = _sanitize_packet(packet)

    redis = request.app.state.redis
    lock_key = f"lock:session:{packet.session_id}"
    acquired = await redis.acquire_lock(lock_key, ttl_seconds=30)
    if not acquired:
        return JSONResponse(
            status_code=503,
            content={"error": "session_busy", "detail": "A request is already being processed for this session"},
            headers={"Retry-After": "1"},
        )

    async def event_stream() -> AsyncGenerator[str, None]:
        try:
            context_rules_output, location_name, user_profile = await _gather_pre_graph(
                request, packet
            )
            mode = classify_mode(packet)
            state = _initial_graph_state(
                request,
                packet,
                context_rules_output,
                location_name,
                user_profile,
                mode=mode,
            )

            final_state: dict = {}
            if mode == "companion":
                async for event in companion_stream(state, final_state):
                    yield sse_frame(event.event, event.data)
            elif mode == "informational":
                async for event in info_stream(state, final_state):
                    yield sse_frame(event.event, event.data)
            else:
                # Safety and monitor stay correctness-first. They use the
                # existing graph and stream only their final no-op/message.
                graph_state = await active_graph.ainvoke(state)
                final_state.update(graph_state)
                response = _agent_response_from_state(packet, final_state, start_ms)
                yield sse_frame("start", {
                    "request_id": packet.request_id,
                    "mode": response.mode,
                    "voice": response.voice,
                    "performance_prompt": response.performance_prompt,
                })
                if response.suppress:
                    yield sse_frame("suppress", {"request_id": packet.request_id})
                elif response.reply_text or response.tts_text:
                    yield sse_frame("segment", {
                        "index": 0,
                        "reply_text": response.reply_text,
                        "tts_text": response.tts_text,
                        "is_final_segment": True,
                    })

            response = _agent_response_from_state(packet, final_state, start_ms)
            metadata = response.model_dump(mode="json")
            yield sse_frame("metadata", metadata)
            yield sse_frame("done", {"request_id": packet.request_id})

            set_log_duration(response.processing_time_ms)
            log.API.info(
                f"POST /v1/process/stream user={packet.user_id} mode={response.mode} "
                f"time={response.processing_time_ms}ms"
            )
            _add_post_response_side_effects(
                background_tasks, request, packet, response, final_state.get("tool_results", [])
            )
        except Exception as exc:
            processing_time_ms = int((time.monotonic() - start_ms) * 1000)
            log.API.error(
                f"POST /v1/process/stream user={packet.user_id} FAILED "
                f"time={processing_time_ms}ms: {exc}"
            )
            yield sse_frame("error", {
                "error": "internal_error",
                "request_id": packet.request_id,
                "message": "An internal error occurred. Please try again.",
            })
            yield sse_frame("done", {"request_id": packet.request_id})
        finally:
            await redis.release_lock(lock_key)

    return StreamingResponse(
        event_stream(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
        },
    )


@router.delete(
    "/profile/cache",
    status_code=204,
    dependencies=[Depends(require_supabase_user)],
)
async def invalidate_profile_cache(request: Request) -> Response:
    """Bust the cached profile for the authenticated user.

    The Flutter Profile screen writes ``profile_data`` directly to
    Supabase; the backend's Redis cache (TTL 10 min) doesn't know about
    that write and would keep serving the stale row for up to 10 minutes.
    The client calls this endpoint right after a successful profile save
    so the very next /v1/process invocation sees fresh data.

    Identity is taken exclusively from ``request.state.user_id`` (set by
    the auth dependency). The endpoint deletes only the authenticated
    user's key — there is no query/body parameter that can redirect the
    delete to another user's cache. Idempotent: a missing key returns 204
    quietly.
    """
    user_id = (getattr(request.state, "user_id", "") or "").strip()
    if not user_id:
        # Defensive — require_supabase_user always populates this; if it
        # didn't, treat as unauthorised rather than guess.
        return JSONResponse(
            status_code=401,
            content={"error": "unauthorized", "detail": "no authenticated user_id"},
        )
    redis = request.app.state.redis
    await redis.delete_cached(f"profile:{user_id}")
    log.API.info(f"[CACHE] Invalidated profile cache for user_id={user_id}")
    return Response(status_code=204)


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
