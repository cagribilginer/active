import asyncio

from app.agent.graph import ActiveState
from app.agent.prompts import build_context_dict, build_conversation_history, build_system_prompt
from app.agent.runner import _build_user_message, extract_map_pins, extract_tts_text, unwrap_json_reply
from app.agent.tts_profile import derive_tts_profile
from app.utils import logging as log


async def companion_node(state: ActiveState) -> dict:
    packet = state["packet"]
    llm = state["llm"]
    tools: dict = state["tools"]
    memory_service = state["memory_service"]
    context_rules_output: dict = state.get("context_rules_output", {})  # type: ignore[assignment]

    # Start memory retrieval immediately (runs concurrently with prompt construction)
    memory_task = asyncio.create_task(
        memory_service.retrieve_relevant_memories(
            user_id=packet.user_id,
            query=packet.input.text,
            top_k=3,
        )
    )

    # Build prompt components while memory fetches
    history = build_conversation_history(packet)
    user_message = _build_user_message(packet)

    # Await memory results
    memories: list[str] = []
    try:
        memories = await memory_task
    except Exception as exc:
        log.AGENT.warning(f"[COMPANION] Memory retrieval failed: {exc}")

    if memories:
        memory_context = "\n".join(f"{i + 1}. {m}" for i, m in enumerate(memories))
    else:
        memory_context = "none"

    location_name: str = state.get("location_name", "")  # type: ignore[assignment]
    profile = state.get("user_profile")  # type: ignore[call-overload]
    context = build_context_dict(
        packet, context_rules_output,
        memory_context=memory_context, location_name=location_name, profile=profile,
    )
    system_prompt = build_system_prompt("companion", context)

    # When the user has opted out of safety routing, block get_route_summary
    # so the agent answers route questions conversationally instead of returning
    # backend-scored routes. The contract: toggle OFF → no route_data ever.
    # ``safety_routing`` stays on the packet (Phase C decision) so toggling
    # the setting takes effect on the very next request, no cache wait.
    safety_routing_enabled = (
        packet.preferences is None or packet.preferences.safety_routing
    )

    tool_results: list[dict] = []
    # Captured destination from a blocked get_route_summary call. Surfaced as
    # `route_intent` in the response so the Flutter client can compute a plain
    # (non-scored) route via direct Google call. List used as a mutable
    # container so the nested closure can write to it without `nonlocal`.
    route_intent_ref: list[dict | None] = [None]

    async def tool_executor(tool_name: str, args: dict) -> dict:
        if tool_name not in tools:
            return {"error": f"unknown tool: {tool_name}"}
        if not safety_routing_enabled and tool_name == "get_route_summary":
            log.AGENT.info(
                "[COMPANION] Blocked get_route_summary — user opted out of safety routing"
            )
            # Capture the destination so the frontend can still draw a route.
            dest_lat = args.get("destination_latitude")
            dest_lng = args.get("destination_longitude")
            if dest_lat is not None and dest_lng is not None:
                route_intent_ref[0] = {
                    "destination_latitude": float(dest_lat),
                    "destination_longitude": float(dest_lng),
                    "origin_latitude": (
                        float(args["origin_latitude"])
                        if args.get("origin_latitude") is not None
                        else None
                    ),
                    "origin_longitude": (
                        float(args["origin_longitude"])
                        if args.get("origin_longitude") is not None
                        else None
                    ),
                    "travel_mode": args.get("mode", "walk"),
                }
            return {
                "error": "Route safety scoring is disabled for this user. "
                "Answer the user's question conversationally without invoking route tools."
            }
        result = await tools[tool_name].execute(args)
        tool_results.append({"tool": tool_name, "args": args, "result": result})
        return result

    raw_reply = await llm.generate_with_tool_loop(
        system_prompt=system_prompt,
        user_message=user_message,
        history=history,
        tool_executor=tool_executor,
        model_tier="quality",
    )
    raw_reply = unwrap_json_reply(raw_reply)

    reply_text, tts_text = extract_tts_text(raw_reply)
    map_pins = extract_map_pins(reply_text, tool_results)
    voice_override = profile.voice if profile is not None else (
        packet.preferences.voice if packet.preferences else None
    )
    tts_profile = derive_tts_profile("companion", context_rules_output, voice_override)

    log.AGENT.info(
        f"[COMPANION] Completed — memories={len(memories)} map_pins={len(map_pins)} voice={tts_profile.voice}"
    )
    return {
        "reply_text": reply_text,
        "tts_text": tts_text,
        "voice": tts_profile.voice,
        "performance_prompt": tts_profile.performance_prompt,
        "map_pins": map_pins,
        "tool_results": tool_results,
        "system_prompt": system_prompt,
        "memory_context": memory_context,
        "route_intent": route_intent_ref[0],
    }
