from typing import Any

from langgraph.graph import END, StateGraph
from typing_extensions import TypedDict

from app.models.agent_response import MapPin
from app.models.context_packet import ContextPacket
from app.models.db_models import UserProfileRow


class ActiveState(TypedDict):
    # ── Input (populated before graph invocation) ─────────────────────────────
    packet: ContextPacket
    llm: Any              # BedrockClient — not serialized, passed by reference
    tools: Any            # dict[str, Tool]
    memory_service: Any   # MemoryService
    safety_agent: Any     # SafetyAgent — for safety node location assessment

    # ── Pre-computed in route handler ─────────────────────────────────────────
    context_rules_output: dict  # from evaluate_context_rules (fatigue, safety, weather)
    location_name: str          # reverse-geocoded place name for system prompt
    user_profile: UserProfileRow | None  # fetched from profiles.profile_data, cached in Redis

    # ── Computed (filled by nodes) ─────────────────────────────────────────────
    mode: str             # "companion" | "informational" | "monitor" | "safety"
    memory_context: str   # retrieved Qdrant summaries, injected into system prompt
    system_prompt: str
    tool_results: list[dict]
    reply_text: str
    tts_text: str
    voice: str | None             # Gemini speaker name (e.g. "Callirrhoe")
    performance_prompt: str | None  # Tone instruction prepended to spoken text by the Flutter client
    suppress: bool               # Phase D — monitor mode no-op signal; route handler skips persistence when True
    map_pins: list[MapPin]
    route_data: dict | None  # populated by safety_node when route tool is called
    route_intent: dict | None  # populated by companion_node when toggle OFF blocks a route tool call


# ── Node stubs (replaced in nodes/ sub-package) ───────────────────────────────

async def _stub_supervisor(state: ActiveState) -> dict:
    from app.agent.nodes.supervisor import supervisor_node
    return await supervisor_node(state)


async def _stub_companion(state: ActiveState) -> dict:
    from app.agent.nodes.companion import companion_node
    return await companion_node(state)


async def _stub_info(state: ActiveState) -> dict:
    from app.agent.nodes.info import info_node
    return await info_node(state)


async def _stub_monitor(state: ActiveState) -> dict:
    from app.agent.nodes.monitor import monitor_node
    return await monitor_node(state)


async def _stub_safety(state: ActiveState) -> dict:
    from app.agent.nodes.safety import safety_node
    return await safety_node(state)


def _route(state: ActiveState) -> str:
    return state.get("mode", "companion")


# ── Graph assembly ─────────────────────────────────────────────────────────────

_builder = StateGraph(ActiveState)

_builder.add_node("supervisor", _stub_supervisor)
_builder.add_node("companion", _stub_companion)
_builder.add_node("info", _stub_info)
_builder.add_node("monitor", _stub_monitor)
_builder.add_node("safety", _stub_safety)

_builder.set_entry_point("supervisor")

_builder.add_conditional_edges(
    "supervisor",
    _route,
    {
        "companion": "companion",
        "informational": "info",
        "monitor": "monitor",
        "safety": "safety",
    },
)

_builder.add_edge("companion", END)
_builder.add_edge("info", END)
_builder.add_edge("monitor", END)
_builder.add_edge("safety", END)

active_graph = _builder.compile()
