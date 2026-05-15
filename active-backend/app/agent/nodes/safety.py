from app.agent.graph import ActiveState
from app.agent.prompts import build_context_dict, build_conversation_history, build_system_prompt
from app.agent.runner import _build_user_message, extract_map_pins, extract_tts_text, unwrap_json_reply
from app.agent.tts_profile import derive_tts_profile
from app.utils import logging as log

_SAFETY_TOOLS = {"evaluate_context_rules", "get_user_profile", "get_route_summary", "search_nearby_places", "get_place_details"}


async def safety_node(state: ActiveState) -> dict:
    packet = state["packet"]
    llm = state["llm"]
    all_tools: dict = state["tools"]
    context_rules_output: dict = state.get("context_rules_output", {})  # type: ignore[assignment]

    safety_tools = {k: v for k, v in all_tools.items() if k in _SAFETY_TOOLS}

    safety_agent = state.get("safety_agent")  # type: ignore[call-overload]
    safety_assessment: dict = {"alert": False}
    if safety_agent is not None:
        location = (packet.location.latitude, packet.location.longitude)
        context = {
            "route_type": "urban",
            "terrain_types": [],
        }
        try:
            safety_assessment = await safety_agent.check_current_location_safety(
                location=location,
                context=context,
                time_of_day=packet.physical.time_of_day,
            )
        except Exception as exc:
            log.AGENT.warning(f"[SAFETY] SafetyAgent call failed: {exc}")

    location_name: str = state.get("location_name", "")  # type: ignore[assignment]
    profile = state.get("user_profile")  # type: ignore[call-overload]
    context_dict = build_context_dict(
        packet, context_rules_output, location_name=location_name, profile=profile,
    )
    system_prompt = build_system_prompt("safety", context_dict)
    history = build_conversation_history(packet)

    base_message = _build_user_message(packet)
    assessment_summary = _format_safety_assessment(safety_assessment)
    location_hint = (
        f"\n\n[USER CURRENT COORDINATES]\n"
        f"origin_latitude: {packet.location.latitude}\n"
        f"origin_longitude: {packet.location.longitude}"
    )
    user_message = f"{base_message}\n\n[SAFETY ASSESSMENT FROM SYSTEM]\n{assessment_summary}{location_hint}"

    tool_results: list[dict] = []

    async def tool_executor(tool_name: str, args: dict) -> dict:
        if tool_name not in safety_tools:
            log.AGENT.warning(f"[SAFETY] Tool {tool_name!r} not available in safety mode — blocked")
            return {"error": f"tool {tool_name!r} not available in safety mode"}
        # Forward the user's local time to get_route_summary so the safety
        # scorer can factor day/night context. The key is prefixed with _ so it
        # remains an internal contract between node and tool — not exposed to
        # the LLM via the tool's `parameters` schema.
        if tool_name == "get_route_summary":
            args = {**args, "_time_of_day": packet.physical.time_of_day}
        result = await safety_tools[tool_name].execute(args)
        tool_results.append({"tool": tool_name, "args": args, "result": result})
        return result

    raw_reply = await llm.generate_with_tool_loop(
        system_prompt=system_prompt,
        user_message=user_message,
        history=history,
        tool_executor=tool_executor,
        max_tokens=512,
    )
    raw_reply = unwrap_json_reply(raw_reply)

    reply_text, tts_text = extract_tts_text(raw_reply)
    map_pins = extract_map_pins(reply_text, tool_results)
    voice_override = profile.voice if profile is not None else (
        packet.preferences.voice if packet.preferences else None
    )
    tts_profile = derive_tts_profile("safety", context_rules_output, voice_override)

    route_data = _extract_route_data(tool_results)

    log.AGENT.info(
        f"[SAFETY] Completed — alert={safety_assessment.get('alert', False)} "
        f"score={safety_assessment.get('safety_score', 'n/a')} "
        f"route_data={'yes' if route_data else 'no'} voice={tts_profile.voice}"
    )
    return {
        "reply_text": reply_text,
        "tts_text": tts_text,
        "voice": tts_profile.voice,
        "performance_prompt": tts_profile.performance_prompt,
        "map_pins": map_pins,
        "tool_results": tool_results,
        "system_prompt": system_prompt,
        "route_data": route_data,
    }


def _format_safety_assessment(assessment: dict) -> str:
    """Format the raw safety assessment dict into a readable summary for the LLM."""
    if not assessment.get("alert"):
        return "Location safety score: GOOD (no alerts triggered). The area appears safe based on available data."
    score = assessment.get("safety_score", "unknown")
    severity = assessment.get("severity", "unknown")
    message = assessment.get("message", "No details available.")
    return (
        f"Location safety score: {score}/100 (severity: {severity})\n"
        f"Assessment: {message}"
    )


def _extract_route_data(tool_results: list[dict]) -> dict | None:
    """Find a get_route_summary result in tool_results and reshape for RouteData."""
    for entry in tool_results:
        if entry.get("tool") != "get_route_summary":
            continue
        result = entry.get("result", {})
        if "error" in result or result.get("primary_route") is None:
            continue
        return {
            "primary_route": result["primary_route"],
            "alternatives": result.get("alternatives", []),
            "origin": tuple(result["origin"]),
            "destination": tuple(result["destination"]),
            "destination_name": "",
            "travel_mode": result.get("travel_mode", "walk"),
        }
    return None
