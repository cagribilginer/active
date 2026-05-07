from app.agent.graph import ActiveState
from app.agent.prompts import build_context_dict, build_conversation_history, build_system_prompt
from app.agent.runner import _build_user_message, clean_for_tts, extract_map_pins, unwrap_json_reply
from app.utils import logging as log

_SAFETY_TOOLS = {"evaluate_context_rules", "get_user_profile"}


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
            )
        except Exception as exc:
            log.AGENT.warning(f"[SAFETY] SafetyAgent call failed: {exc}")

    location_name: str = state.get("location_name", "")  # type: ignore[assignment]
    context_dict = build_context_dict(packet, context_rules_output, location_name=location_name)
    system_prompt = build_system_prompt("safety", context_dict)
    history = build_conversation_history(packet)

    base_message = _build_user_message(packet)
    assessment_summary = _format_safety_assessment(safety_assessment)
    user_message = f"{base_message}\n\n[SAFETY ASSESSMENT FROM SYSTEM]\n{assessment_summary}"

    tool_results: list[dict] = []

    async def tool_executor(tool_name: str, args: dict) -> dict:
        if tool_name not in safety_tools:
            log.AGENT.warning(f"[SAFETY] Tool {tool_name!r} not available in safety mode — blocked")
            return {"error": f"tool {tool_name!r} not available in safety mode"}
        result = await safety_tools[tool_name].execute(args)
        tool_results.append({"tool": tool_name, "args": args, "result": result})
        return result

    reply_text = await llm.generate_with_tool_loop(
        system_prompt=system_prompt,
        user_message=user_message,
        history=history,
        tool_executor=tool_executor,
        max_tokens=512,
    )
    reply_text = unwrap_json_reply(reply_text)

    tts_text = clean_for_tts(reply_text)
    map_pins = extract_map_pins(reply_text, tool_results)

    log.AGENT.info(
        f"[SAFETY] Completed — alert={safety_assessment.get('alert', False)} "
        f"score={safety_assessment.get('safety_score', 'n/a')}"
    )
    return {
        "reply_text": reply_text,
        "tts_text": tts_text,
        "map_pins": map_pins,
        "tool_results": tool_results,
        "system_prompt": system_prompt,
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
