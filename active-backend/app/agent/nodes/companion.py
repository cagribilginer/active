import asyncio

from app.agent.graph import ActiveState
from app.agent.prompts import build_context_dict, build_conversation_history, build_system_prompt
from app.agent.runner import _build_user_message, extract_map_pins, extract_tts_text, unwrap_json_reply
from app.agent.tts_profile import derive_tts_profile
from app.utils import logging as log


# Lowercased substrings whose presence in the user's text signals a route /
# directions / navigation intent. Used as a safety-net so we can synthesize
# a `route_intent` from Places tool results when the LLM forgets to call
# get_route_summary on a safety-off turn.
_ROUTE_LIKE_KEYWORDS: tuple[str, ...] = (
    "navigate", "navigation", "directions", "direction",
    "route to", "route back", "way to", "way back",
    "how to get", "how do i get", "how do i reach",
    "take me to", "get me to", "lead me to",
    "walk to", "walk me to", "walking to",
    "going to", "head to", "head over to", "heading to",
    "drive to", "transit to",
    " to there", "to it",
)

# Squared-distance threshold (lat/lng degrees²) for matching destination
# coordinates back to a previously fetched place. ~0.0005° ≈ 55 m at
# Istanbul-ish latitudes — generous enough to handle Routes-API snapping.
_DEST_NAME_MATCH_DEG_SQ: float = 5e-7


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

    # Append the user's current coordinates to the user message so the LLM
    # has a clean structured copy to forward into get_route_summary args.
    # Mirrors what safety_node already does for its routing contract.
    location_hint = (
        f"\n\n[USER CURRENT COORDINATES]\n"
        f"origin_latitude: {packet.location.latitude}\n"
        f"origin_longitude: {packet.location.longitude}"
    )
    user_message = f"{user_message}{location_hint}"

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
                dest_lat_f = float(dest_lat)
                dest_lng_f = float(dest_lng)
                # Prefer an explicit name from the args; otherwise look it up
                # from earlier Places tool results that match the destination.
                dest_name = args.get("destination_name")
                if not dest_name:
                    dest_name = _lookup_place_name_for_coords(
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

    raw_reply = await llm.generate_with_tool_loop(
        system_prompt=system_prompt,
        user_message=user_message,
        history=history,
        tool_executor=tool_executor,
        model_tier="quality",
    )
    raw_reply = unwrap_json_reply(raw_reply)

    # Safety-net: if the user clearly asked to navigate / get directions but
    # the LLM never invoked get_route_summary (so the interception above never
    # fired), synthesize a route_intent from any Places tool results we have.
    # Toggle-OFF only — when safety routing is enabled this path is handled by
    # the SafetyAgent / SafetyNode pipeline.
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
            log.AGENT.info(
                "[COMPANION] Synthesized route_intent from Places tool results — "
                "model did not call get_route_summary"
            )
            route_intent_ref[0] = synthesized

    reply_text, tts_text = extract_tts_text(raw_reply)
    map_pins = extract_map_pins(reply_text, tool_results)
    voice_override = profile.voice if profile is not None else (
        packet.preferences.voice if packet.preferences else None
    )
    tts_profile = derive_tts_profile("companion", context_rules_output, voice_override)

    log.AGENT.info(
        f"[COMPANION] Completed — memories={len(memories)} map_pins={len(map_pins)} "
        f"route_intent={'yes' if route_intent_ref[0] else 'no'} voice={tts_profile.voice}"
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


# ── Helpers ───────────────────────────────────────────────────────────────────


def _is_route_like_text(text: str | None) -> bool:
    """True when the user's text reads like a directions / navigation ask."""
    if not text:
        return False
    lowered = text.lower()
    return any(kw in lowered for kw in _ROUTE_LIKE_KEYWORDS)


def _lookup_place_name_for_coords(
    tool_results: list[dict],
    target_lat: float,
    target_lng: float,
) -> str | None:
    """Best-effort: find the Places tool result whose coordinates match the
    target (within ~55 m) and return its name. Lets the captured route_intent
    carry a human-readable destination_name even though the LLM tool schema
    only takes lat/lng."""
    best_name: str | None = None
    best_dist_sq = _DEST_NAME_MATCH_DEG_SQ
    for entry in tool_results:
        result = entry.get("result", {})
        if not isinstance(result, dict) or "error" in result:
            continue
        tool_name = entry.get("tool")
        if tool_name == "get_place_details":
            name = result.get("name")
            d = _coord_distance_sq(result, target_lat, target_lng)
            if name and d is not None and d < best_dist_sq:
                best_dist_sq = d
                best_name = str(name)
        elif tool_name == "search_nearby_places":
            for hit in result.get("results", []) or []:
                if not isinstance(hit, dict):
                    continue
                name = hit.get("name")
                d = _coord_distance_sq(hit, target_lat, target_lng)
                if name and d is not None and d < best_dist_sq:
                    best_dist_sq = d
                    best_name = str(name)
    return best_name


def _synthesize_route_intent_from_tools(
    tool_results: list[dict],
    *,
    origin_lat: float,
    origin_lng: float,
) -> dict | None:
    """Pick the freshest Places tool result with valid coords as the
    destination so we can hand the Flutter client a route_intent even when
    the LLM forgot to call get_route_summary. Walks tool_results in reverse
    so the most recently fetched place wins (closer to current intent)."""
    for entry in reversed(tool_results):
        result = entry.get("result", {})
        if not isinstance(result, dict) or "error" in result:
            continue
        tool_name = entry.get("tool")
        if tool_name == "get_place_details":
            lat = result.get("latitude")
            lng = result.get("longitude")
            if lat is None or lng is None:
                continue
            return {
                "destination_latitude": float(lat),
                "destination_longitude": float(lng),
                "origin_latitude": float(origin_lat),
                "origin_longitude": float(origin_lng),
                "destination_name": str(result.get("name") or ""),
                "travel_mode": "walk",
            }
        if tool_name == "search_nearby_places":
            hits = result.get("results", []) or []
            for hit in hits:
                if not isinstance(hit, dict):
                    continue
                lat = hit.get("latitude")
                lng = hit.get("longitude")
                if lat is None or lng is None:
                    continue
                return {
                    "destination_latitude": float(lat),
                    "destination_longitude": float(lng),
                    "origin_latitude": float(origin_lat),
                    "origin_longitude": float(origin_lng),
                    "destination_name": str(hit.get("name") or ""),
                    "travel_mode": "walk",
                }
    return None


def _coord_distance_sq(
    obj: dict, target_lat: float, target_lng: float
) -> float | None:
    """Squared lat/lng degree distance between obj and target, or None when
    obj does not carry usable latitude/longitude fields."""
    lat = obj.get("latitude")
    lng = obj.get("longitude")
    if lat is None or lng is None:
        return None
    try:
        return (float(lat) - target_lat) ** 2 + (float(lng) - target_lng) ** 2
    except (TypeError, ValueError):
        return None
