from app.agent.graph import ActiveState
from app.agent.prompts import build_context_dict, build_conversation_history, build_system_prompt
from app.agent.runner import _build_user_message, clean_for_tts, extract_ar_overlays
from app.utils import logging as log


async def companion_node(state: ActiveState) -> dict:
    packet = state["packet"]
    gemini = state["gemini"]
    tools: dict = state["tools"]
    memory_service = state["memory_service"]
    context_rules_output: dict = state.get("context_rules_output", {})  # type: ignore[assignment]

    # Retrieve semantically relevant memories for this user/query
    memories: list[str] = []
    try:
        memories = await memory_service.retrieve_relevant_memories(
            user_id=packet.user_id,
            query=packet.input.text,
            top_k=3,
        )
    except Exception as exc:
        log.AGENT.warning(f"[COMPANION] Memory retrieval failed: {exc}")

    if memories:
        memory_context = "\n".join(f"{i + 1}. {m}" for i, m in enumerate(memories))
    else:
        memory_context = "none"

    context = build_context_dict(packet, context_rules_output, memory_context=memory_context)
    system_prompt = build_system_prompt("companion", context)
    history = build_conversation_history(packet)
    user_message = _build_user_message(packet)

    tool_results: list[dict] = []

    async def tool_executor(tool_name: str, args: dict) -> dict:
        if tool_name not in tools:
            return {"error": f"unknown tool: {tool_name}"}
        result = await tools[tool_name].execute(args)
        tool_results.append({"tool": tool_name, "args": args, "result": result})
        return result

    reply_text = await gemini.generate_with_tool_loop(
        system_prompt=system_prompt,
        user_message=user_message,
        history=history,
        tool_executor=tool_executor,
        model_tier="quality",
    )

    tts_text = clean_for_tts(reply_text)
    ar_overlays = extract_ar_overlays(reply_text, tool_results)

    log.AGENT.info(
        f"[COMPANION] Completed — memories={len(memories)} ar_overlays={len(ar_overlays)}"
    )
    return {
        "reply_text": reply_text,
        "tts_text": tts_text,
        "ar_overlays": ar_overlays,
        "tool_results": tool_results,
        "system_prompt": system_prompt,
        "memory_context": memory_context,
    }
