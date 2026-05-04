from app.agent.graph import ActiveState
from app.agent.mode_classifier import classify_mode
from app.utils import logging as log


async def supervisor_node(state: ActiveState) -> dict:
    packet = state["packet"]
    mode = classify_mode(packet)
    log.AGENT.info(f"[SUPERVISOR] modality={packet.input.modality} → mode={mode}")
    return {"mode": mode}
