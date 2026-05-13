from collections.abc import AsyncGenerator

from app.agent.graph import ActiveState
from app.agent.nodes.companion import (
    _is_route_like_text,
    _lookup_place_name_for_coords,
    _synthesize_route_intent_from_tools,
)
from app.agent.nodes.info import _INFO_TOOLS
from app.agent.prompts import build_context_dict, build_conversation_history, build_system_prompt
from app.agent.runner import (
    StreamingTextSegmenter,
    _build_user_message,
    clean_stream_segment,
    extract_map_pins,
    extract_tts_text,
    unwrap_json_reply,
)
from app.agent.tts_profile import derive_tts_profile
from app.models.streaming import AgentStreamEvent
from app.utils import logging as log


async def companion_stream(
    state: ActiveState,
    final_state: dict,
) -> AsyncGenerator[AgentStreamEvent, None]:
    """Streaming companion node.

    Mirrors `companion_node` behavior but emits committed text/TTS segments as
    they arrive. Final metadata is written into [final_state] for route handler
    side effects and the final `metadata` SSE event.
    """

    packet = state["packet"]
    llm = state["llm"]
    tools: dict = state["tools"]
    memory_service = state["memory_service"]
    context_rules_output: dict = state.get("context_rules_output", {})  # type: ignore[assignment]

    memories: list[str] = []
    try:
        memories = await memory_service.retrieve_relevant_memories(
            user_id=packet.user_id,
            query=packet.input.text,
            top_k=3,
        )
    except Exception as exc:
        log.AGENT.warning(f"[COMPANION:STREAM] Memory retrieval failed: {exc}")

    memory_context = "\n".join(f"{i + 1}. {m}" for i, m in enumerate(memories)) if memories else "none"
    location_name: str = state.get("location_name", "")  # type: ignore[assignment]
    profile = state.get("user_profile")  # type: ignore[call-overload]
    context = build_context_dict(
        packet, context_rules_output,
        memory_context=memory_context, location_name=location_name, profile=profile,
    )
    system_prompt = build_system_prompt("companion", context)
    history = build_conversation_history(packet)
    user_message = _build_user_message(packet)
    user_message = (
        f"{user_message}\n\n[USER CURRENT COORDINATES]\n"
        f"origin_latitude: {packet.location.latitude}\n"
        f"origin_longitude: {packet.location.longitude}"
    )

    voice_override = profile.voice if profile is not None else (
        packet.preferences.voice if packet.preferences else None
    )
    tts_profile = derive_tts_profile("companion", context_rules_output, voice_override)
    yield AgentStreamEvent(event="start", data={
        "request_id": packet.request_id,
        "mode": "companion",
        "voice": tts_profile.voice,
        "performance_prompt": tts_profile.performance_prompt,
    })

    safety_routing_enabled = (
        packet.preferences is None or packet.preferences.safety_routing
    )
    tool_results: list[dict] = []
    route_intent_ref: list[dict | None] = [None]

    async def tool_executor(tool_name: str, args: dict) -> dict:
        if tool_name not in tools:
            return {"error": f"unknown tool: {tool_name}"}
        if not safety_routing_enabled and tool_name == "get_route_summary":
            log.AGENT.info(
                "[COMPANION:STREAM] Blocked get_route_summary — user opted out of safety routing"
            )
            dest_lat = args.get("destination_latitude")
            dest_lng = args.get("destination_longitude")
            if dest_lat is not None and dest_lng is not None:
                dest_lat_f = float(dest_lat)
                dest_lng_f = float(dest_lng)
                dest_name = args.get("destination_name") or _lookup_place_name_for_coords(
                    tool_results, dest_lat_f, dest_lng_f
                )
                route_intent_ref[0] = {
                    "destination_latitude": dest_lat_f,
                    "destination_longitude": dest_lng_f,
                    "origin_latitude": (
                        float(args["origin_latitude"])
                        if args.get("origin_latitude") is not None
                        else float(packet.location.latitude)
                    ),
                    "origin_longitude": (
                        float(args["origin_longitude"])
                        if args.get("origin_longitude") is not None
                        else float(packet.location.longitude)
                    ),
                    "destination_name": str(dest_name or ""),
                    "travel_mode": args.get("mode", "walk"),
                }
            return {
                "error": "Route safety scoring is disabled for this user. "
                "Answer the user's question conversationally without invoking route tools."
            }
        result = await tools[tool_name].execute(args)
        tool_results.append({"tool": tool_name, "args": args, "result": result})
        return result

    raw_reply = ""
    async for item in stream_segments(
        llm.generate_with_tool_loop_stream(
            system_prompt=system_prompt,
            user_message=user_message,
            history=history,
            tool_executor=tool_executor,
            model_tier="quality",
        ),
        mode="companion",
    ):
        if isinstance(item, AgentStreamEvent):
            yield item
        else:
            raw_reply = item

    if (
        not safety_routing_enabled
        and route_intent_ref[0] is None
        and _is_route_like_text(packet.input.text)
    ):
        synthesized = _synthesize_route_intent_from_tools(
            tool_results,
            origin_lat=float(packet.location.latitude),
            origin_lng=float(packet.location.longitude),
        )
        if synthesized is not None:
            route_intent_ref[0] = synthesized

    reply_text, tts_text = extract_tts_text(unwrap_json_reply(raw_reply))
    map_pins = extract_map_pins(reply_text, tool_results)
    final_state.update({
        "mode": "companion",
        "reply_text": reply_text,
        "tts_text": tts_text,
        "voice": tts_profile.voice,
        "performance_prompt": tts_profile.performance_prompt,
        "map_pins": map_pins,
        "tool_results": tool_results,
        "system_prompt": system_prompt,
        "memory_context": memory_context,
        "route_intent": route_intent_ref[0],
        "suppress": False,
    })


async def info_stream(
    state: ActiveState,
    final_state: dict,
) -> AsyncGenerator[AgentStreamEvent, None]:
    packet = state["packet"]
    llm = state["llm"]
    all_tools: dict = state["tools"]
    context_rules_output: dict = state.get("context_rules_output", {})  # type: ignore[assignment]
    info_tools = {k: v for k, v in all_tools.items() if k in _INFO_TOOLS}

    location_name: str = state.get("location_name", "")  # type: ignore[assignment]
    profile = state.get("user_profile")  # type: ignore[call-overload]
    context = build_context_dict(
        packet, context_rules_output, location_name=location_name, profile=profile,
    )
    system_prompt = build_system_prompt("informational", context)
    history = build_conversation_history(packet)
    user_message = _build_user_message(packet)

    voice_override = profile.voice if profile is not None else (
        packet.preferences.voice if packet.preferences else None
    )
    tts_profile = derive_tts_profile("informational", context_rules_output, voice_override)
    yield AgentStreamEvent(event="start", data={
        "request_id": packet.request_id,
        "mode": "informational",
        "voice": tts_profile.voice,
        "performance_prompt": tts_profile.performance_prompt,
    })

    tool_results: list[dict] = []

    async def tool_executor(tool_name: str, args: dict) -> dict:
        if tool_name not in info_tools:
            return {"error": f"tool {tool_name!r} not available in informational mode"}
        result = await info_tools[tool_name].execute(args)
        tool_results.append({"tool": tool_name, "args": args, "result": result})
        return result

    raw_reply = ""
    async for item in stream_segments(
        llm.generate_with_tool_loop_stream(
            system_prompt=system_prompt,
            user_message=user_message,
            history=history,
            tool_executor=tool_executor,
            max_tokens=512,
        ),
        mode="informational",
    ):
        if isinstance(item, AgentStreamEvent):
            yield item
        else:
            raw_reply = item

    reply_text, tts_text = extract_tts_text(unwrap_json_reply(raw_reply))
    map_pins = extract_map_pins(reply_text, tool_results)
    final_state.update({
        "mode": "informational",
        "reply_text": reply_text,
        "tts_text": tts_text,
        "voice": tts_profile.voice,
        "performance_prompt": tts_profile.performance_prompt,
        "map_pins": map_pins,
        "tool_results": tool_results,
        "system_prompt": system_prompt,
        "suppress": False,
    })


async def stream_segments(
    llm_events: AsyncGenerator[dict, None],
    *,
    mode: str,
) -> AsyncGenerator[AgentStreamEvent | str, None]:
    segmenter = StreamingTextSegmenter()
    raw_parts: list[str] = []
    index = 0

    async for llm_event in llm_events:
        if llm_event.get("type") == "using_tool":
            yield AgentStreamEvent(
                event="using_tool",
                data={"name": llm_event.get("name", ""), "mode": mode},
            )
            continue
        if llm_event.get("type") != "text_delta":
            continue
        delta = str(llm_event.get("text", ""))
        raw_parts.append(delta)
        for segment in segmenter.push(delta):
            reply_text, tts_text = clean_stream_segment(segment)
            if reply_text or tts_text:
                yield AgentStreamEvent(event="segment", data={
                    "index": index,
                    "reply_text": reply_text,
                    "tts_text": tts_text,
                    "is_final_segment": False,
                })
                index += 1

    for segment in segmenter.flush():
        reply_text, tts_text = clean_stream_segment(segment)
        if reply_text or tts_text:
            yield AgentStreamEvent(event="segment", data={
                "index": index,
                "reply_text": reply_text,
                "tts_text": tts_text,
                "is_final_segment": True,
            })
            index += 1

    yield "".join(raw_parts)
