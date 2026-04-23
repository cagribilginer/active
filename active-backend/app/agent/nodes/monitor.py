from app.agent.graph import ActiveState
from app.agent.prompts import build_context_dict, build_conversation_history, build_system_prompt
from app.agent.runner import _build_user_message, clean_for_tts, extract_ar_overlays
from app.utils import logging as log

_MONITOR_TOOLS = {"evaluate_context_rules", "get_user_profile"}


async def monitor_node(state: ActiveState) -> dict:
    packet = state["packet"]
    gemini = state["gemini"]
    all_tools: dict = state["tools"]
    context_rules_output: dict = state.get("context_rules_output", {})  # type: ignore[assignment]

    monitor_tools = {k: v for k, v in all_tools.items() if k in _MONITOR_TOOLS}

    context = build_context_dict(packet, context_rules_output)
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

    reply_text = await gemini.generate_with_tool_loop(
        system_prompt=system_prompt,
        user_message=user_message,
        history=history,
        tool_executor=tool_executor,
    )

    tts_text = clean_for_tts(reply_text)
    ar_overlays = extract_ar_overlays(reply_text, tool_results)

    log.AGENT.info(f"[MONITOR] Completed — reply={reply_text[:60]!r}")
    return {
        "reply_text": reply_text,
        "tts_text": tts_text,
        "ar_overlays": ar_overlays,
        "tool_results": tool_results,
        "system_prompt": system_prompt,
    }
