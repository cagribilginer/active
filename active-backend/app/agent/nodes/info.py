from app.agent.graph import ActiveState
from app.agent.prompts import build_context_dict, build_conversation_history, build_system_prompt
from app.agent.runner import _build_user_message, extract_map_pins, extract_tts_text, unwrap_json_reply
from app.agent.tts_profile import derive_tts_profile
from app.utils import logging as log

_INFO_TOOLS = {"get_place_details", "search_nearby_places"}


async def info_node(state: ActiveState) -> dict:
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

    tool_results: list[dict] = []

    async def tool_executor(tool_name: str, args: dict) -> dict:
        if tool_name not in info_tools:
            log.AGENT.warning(f"[INFO] Tool {tool_name!r} not available in info mode — blocked")
            return {"error": f"tool {tool_name!r} not available in informational mode"}
        result = await info_tools[tool_name].execute(args)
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
    tts_profile = derive_tts_profile("informational", context_rules_output, voice_override)

    log.AGENT.info(f"[INFO] Completed — {len(map_pins)} map pins voice={tts_profile.voice}")
    return {
        "reply_text": reply_text,
        "tts_text": tts_text,
        "voice": tts_profile.voice,
        "performance_prompt": tts_profile.performance_prompt,
        "map_pins": map_pins,
        "tool_results": tool_results,
        "system_prompt": system_prompt,
    }
