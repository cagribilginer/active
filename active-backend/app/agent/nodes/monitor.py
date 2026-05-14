from app.agent.graph import ActiveState
from app.agent.prompts import build_context_dict, build_conversation_history, build_system_prompt
from app.agent.runner import _build_user_message, extract_map_pins, extract_tts_text, unwrap_json_reply
from app.agent.tts_profile import derive_tts_profile
from app.utils import logging as log

_MONITOR_TOOLS = {"evaluate_context_rules", "get_user_profile"}

# Sentinel the monitor LLM returns when it has decided there is nothing
# worth saying. Documented in MONITOR_BLOCK of app/agent/prompts.py.
NO_MESSAGE_SENTINEL = "__no_message__"


async def monitor_node(state: ActiveState) -> dict:
    packet = state["packet"]
    llm = state["llm"]
    all_tools: dict = state["tools"]
    context_rules_output: dict = state.get("context_rules_output", {})  # type: ignore[assignment]

    monitor_tools = {k: v for k, v in all_tools.items() if k in _MONITOR_TOOLS}

    location_name: str = state.get("location_name", "")  # type: ignore[assignment]
    profile = state.get("user_profile")  # type: ignore[call-overload]
    context = build_context_dict(
        packet, context_rules_output, location_name=location_name, profile=profile,
    )
    system_prompt = build_system_prompt("monitor", context)
    history = build_conversation_history(packet)
    user_message = _build_user_message(packet)

    tool_results: list[dict] = []

    async def tool_executor(tool_name: str, args: dict) -> dict:
        if tool_name not in monitor_tools:
            log.AGENT.warning(f"[MONITOR] Tool {tool_name!r} not available in monitor mode — blocked")
            return {"error": f"tool {tool_name!r} not available in monitor mode"}
        result = await monitor_tools[tool_name].execute(args)
        tool_results.append({"tool": tool_name, "args": args, "result": result})
        return result

    raw_reply = await llm.generate_with_tool_loop(
        system_prompt=system_prompt,
        user_message=user_message,
        history=history,
        tool_executor=tool_executor,
        max_tokens=256,
    )
    raw_reply = unwrap_json_reply(raw_reply)

    reply_text, tts_text = extract_tts_text(raw_reply)
    map_pins = extract_map_pins(reply_text, tool_results)
    voice_override = profile.voice if profile is not None else (
        packet.preferences.voice if packet.preferences else None
    )
    tts_profile = derive_tts_profile("monitor", context_rules_output, voice_override)


    # facing fields.
    #
    # Two failure modes require checking raw_reply in addition to reply_text:
    # 1. The LLM embeds the sentinel in prose ("Nothing to say. __no_message__")
    #    so reply_text.strip() != NO_MESSAGE_SENTINEL even though intent is clear.
    # 2. clean_for_tts strips the surrounding double-underscores via its italic
    #    regex (_{1,2}([^_]+)_{1,2}), corrupting tts_text to "nomessage__." so
    #    the tts_text equality check is unreliable as a fallback.
    #
    # Checking raw_reply (pre-TTS-cleaning) is safe for monitor because the
    # user message is always the __monitor__ system trigger — the LLM never has
    # a legitimate reason to mention the sentinel in a real response.
    suppress = (
        NO_MESSAGE_SENTINEL in raw_reply
        or reply_text.strip() == NO_MESSAGE_SENTINEL
    )
    if suppress:
        log.AGENT.info("[MONITOR] No-message sentinel — suppressing response")
        reply_text = ""
        tts_text = ""
        map_pins = []

    log.AGENT.info(
        f"[MONITOR] Completed — suppress={suppress} reply={reply_text[:60]!r} voice={tts_profile.voice}"
    )
    return {
        "reply_text": reply_text,
        "tts_text": tts_text,
        "voice": tts_profile.voice,
        "performance_prompt": tts_profile.performance_prompt,
        "suppress": suppress,
        "map_pins": map_pins,
        "tool_results": tool_results,
        "system_prompt": system_prompt,
    }
