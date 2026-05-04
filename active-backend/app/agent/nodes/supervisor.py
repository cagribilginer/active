import json

from app.agent.graph import ActiveState
from app.utils import logging as log

_SYSTEM_PROMPT = """You are a routing agent for an AR travel companion app.
Given a ContextPacket summary, classify which specialist should handle the request.

Return ONLY valid JSON with a single key: {"mode": "<value>"}

Routing rules (apply in order):
1. modality == "ar_tap"  → "informational"
2. modality == "auto"    → "monitor"
3. voice/text with recommendation keywords (find, suggest, where should, what's good, looking for, nearby, around here) → "companion"
4. voice/text asking a factual question about a specific named place → "informational"
5. Default → "companion"

Valid mode values: "companion", "informational", "monitor"
"""


async def supervisor_node(state: ActiveState) -> dict:
    packet = state["packet"]
    llm = state["llm"]
    modality = packet.input.modality

    # Deterministic routing — skip LLM call for unambiguous modalities
    if modality == "ar_tap":
        log.AGENT.info("[SUPERVISOR] modality=ar_tap → mode=informational (fast-path)")
        return {"mode": "informational"}
    if modality == "auto":
        log.AGENT.info("[SUPERVISOR] modality=auto → mode=monitor (fast-path)")
        return {"mode": "monitor"}

    user_message = (
        f"modality={modality}\n"
        f"text={packet.input.text!r}\n"
        f"ar_tap_place_id={packet.input.ar_tap.place_id if packet.input.ar_tap else 'none'}"
    )

    mode = "companion"  # safe default
    try:
        raw = await llm.generate_json(_SYSTEM_PROMPT, user_message)
        parsed = json.loads(raw)
        candidate = str(parsed.get("mode", "companion")).lower()
        if candidate in {"companion", "informational", "monitor"}:
            mode = candidate
    except Exception as exc:
        log.AGENT.warning(f"[SUPERVISOR] Routing failed, defaulting to companion: {exc}")

    log.AGENT.info(f"[SUPERVISOR] modality={modality} → mode={mode}")
    return {"mode": mode}
