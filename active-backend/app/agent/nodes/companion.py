import asyncio

from app.agent.graph import ActiveState
from app.agent.prompts import build_context_dict, build_conversation_history, build_system_prompt
from app.agent.runner import _build_user_message, clean_for_tts, extract_map_pins, unwrap_json_reply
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
    context = build_context_dict(packet, context_rules_output, memory_context=memory_context, location_name=location_name)
    system_prompt = build_system_prompt("companion", context)

    tool_results: list[dict] = []

    async def tool_executor(tool_name: str, args: dict) -> dict:
        if tool_name not in tools:
            return {"error": f"unknown tool: {tool_name}"}
        result = await tools[tool_name].execute(args)
        tool_results.append({"tool": tool_name, "args": args, "result": result})
        return result

    reply_text = await llm.generate_with_tool_loop(
        system_prompt=system_prompt,
        user_message=user_message,
        history=history,
        tool_executor=tool_executor,
        model_tier="quality",
    )
    reply_text = unwrap_json_reply(reply_text)

    tts_text = clean_for_tts(reply_text)

    raw_map_pins = extract_map_pins(reply_text, tool_results)

    seen = set()
    map_pins = []

    # no duplicate pins based on place_id, name, or title
    for pin in raw_map_pins:
        key = (
            pin.get("place_id")
            or pin.get("placeId")
            or pin.get("name")
            or pin.get("title")
        )

        if not key:
            map_pins.append(pin)
            continue

        key = str(key).strip().lower()

        if key in seen:
            continue

        seen.add(key)
        map_pins.append(pin)

    log.AGENT.info(
        f"[COMPANION] Completed — memories={len(memories)} map_pins={len(map_pins)}"
    )
    return {
        "reply_text": reply_text,
        "tts_text": tts_text,
        "map_pins": map_pins,
        "tool_results": tool_results,
        "system_prompt": system_prompt,
        "memory_context": memory_context,
    }
