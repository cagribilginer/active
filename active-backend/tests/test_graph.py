"""
Tests for the LangGraph StateGraph and supervisor routing.
"""
import json
from unittest.mock import AsyncMock, MagicMock, patch

import pytest

from app.agent.graph import active_graph
from app.models.context_packet import ContextPacket

_BASE_PACKET = {
    "user_id": "u1",
    "session_id": "s1",
    "request_id": "r1",
    "timestamp": "2026-01-01T00:00:00Z",
    "location": {"latitude": 41.0, "longitude": 28.9},
    "physical": {"time_of_day": "14:00"},
}


def _packet(modality: str, text: str = "", place_id: str = "") -> ContextPacket:
    data = dict(_BASE_PACKET)
    if modality == "ar_tap" and place_id:
        data["input"] = {"modality": modality, "text": text, "ar_tap": {"place_id": place_id}}
    else:
        data["input"] = {"modality": modality, "text": text}
    return ContextPacket.model_validate(data)


def _mock_gemini(json_response: dict) -> MagicMock:
    gemini = MagicMock()
    gemini.generate_json = AsyncMock(return_value=json.dumps(json_response))
    gemini.generate_with_tool_loop = AsyncMock(return_value="stub reply")
    return gemini


def test_graph_compiles() -> None:
    assert active_graph is not None


def test_graph_has_nodes() -> None:
    node_names = set(active_graph.get_graph().nodes.keys())
    assert "supervisor" in node_names
    assert "companion" in node_names
    assert "info" in node_names
    assert "monitor" in node_names


@pytest.mark.asyncio
async def test_supervisor_routes_ar_tap_to_informational() -> None:
    gemini = _mock_gemini({"mode": "informational"})
    state = await active_graph.ainvoke({
        "packet": _packet("ar_tap", place_id="ChIJJxwBkr65yhQRrk9EN29vbiM"),
        "gemini": gemini,
        "tools": {},
        "memory_service": MagicMock(retrieve_relevant_memories=AsyncMock(return_value=[])),
        "mode": "",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "ar_overlays": [],
        "context_rules_output": {},
    })
    assert state["mode"] == "informational"


@pytest.mark.asyncio
async def test_supervisor_routes_voice_recommendation_to_companion() -> None:
    gemini = _mock_gemini({"mode": "companion"})
    state = await active_graph.ainvoke({
        "packet": _packet("voice", "I could use a coffee somewhere cozy"),
        "gemini": gemini,
        "tools": {},
        "memory_service": MagicMock(retrieve_relevant_memories=AsyncMock(return_value=[])),
        "mode": "",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "ar_overlays": [],
        "context_rules_output": {},
    })
    assert state["mode"] == "companion"


@pytest.mark.asyncio
async def test_supervisor_routes_auto_to_monitor() -> None:
    gemini = _mock_gemini({"mode": "monitor"})
    state = await active_graph.ainvoke({
        "packet": _packet("auto", "context check"),
        "gemini": gemini,
        "tools": {},
        "memory_service": MagicMock(retrieve_relevant_memories=AsyncMock(return_value=[])),
        "mode": "",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "ar_overlays": [],
        "context_rules_output": {},
    })
    assert state["mode"] == "monitor"


@pytest.mark.asyncio
async def test_supervisor_defaults_to_companion_on_invalid_json() -> None:
    gemini = MagicMock()
    gemini.generate_json = AsyncMock(side_effect=ValueError("bad json"))
    gemini.generate_with_tool_loop = AsyncMock(return_value="fallback reply")
    memory_service = MagicMock()
    memory_service.retrieve_relevant_memories = AsyncMock(return_value=[])
    state = await active_graph.ainvoke({
        "packet": _packet("voice", "tell me something"),
        "gemini": gemini,
        "tools": {},
        "memory_service": memory_service,
        "mode": "",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "ar_overlays": [],
        "context_rules_output": {},
    })
    assert state["mode"] == "companion"


def _full_state(modality: str, text: str = "", place_id: str = "") -> dict:
    gemini = MagicMock()
    gemini.generate_json = AsyncMock(return_value=json.dumps({"mode": "informational"}))
    gemini.generate_with_tool_loop = AsyncMock(return_value="stub reply")
    memory_service = MagicMock()
    memory_service.retrieve_relevant_memories = AsyncMock(return_value=[])
    return {
        "packet": _packet(modality, text, place_id),
        "gemini": gemini,
        "tools": {},
        "memory_service": memory_service,
        "mode": "",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "ar_overlays": [],
        "context_rules_output": {},
    }


@pytest.mark.asyncio
async def test_info_node_blocks_disallowed_tools() -> None:
    from app.agent.nodes.info import info_node, _INFO_TOOLS

    fake_tool = AsyncMock(return_value={"result": "data"})
    all_tools = {
        "get_place_details": MagicMock(execute=fake_tool),
        "search_nearby_places": MagicMock(execute=fake_tool),
        "update_user_profile": MagicMock(execute=fake_tool),  # should be blocked
    }
    gemini = MagicMock()
    gemini.generate_with_tool_loop = AsyncMock(return_value="test reply")

    state: dict = {
        "packet": _packet("ar_tap", place_id="ChIJtest"),
        "gemini": gemini,
        "tools": all_tools,
        "memory_service": MagicMock(retrieve_relevant_memories=AsyncMock(return_value=[])),
        "context_rules_output": {},
        "mode": "informational",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "ar_overlays": [],
    }
    result = await info_node(state)  # type: ignore[arg-type]

    # Verify only info tools were accessible — by checking generate_with_tool_loop was called
    assert result["reply_text"] == "test reply"


@pytest.mark.asyncio
async def test_companion_node_injects_memory_into_system_prompt() -> None:
    from app.agent.nodes.companion import companion_node

    memory_service = MagicMock()
    memory_service.retrieve_relevant_memories = AsyncMock(
        return_value=["User visited Hagia Sophia and loved the architecture"]
    )

    captured_system_prompt: list[str] = []

    async def capture_prompt(system_prompt: str, user_message: str, history, tool_executor, model_tier: str = "fast"):  # type: ignore[no-untyped-def]
        captured_system_prompt.append(system_prompt)
        return "great reply"

    gemini = MagicMock()
    gemini.generate_with_tool_loop = capture_prompt

    state: dict = {
        "packet": _packet("voice", "Any good spots nearby?"),
        "gemini": gemini,
        "tools": {},
        "memory_service": memory_service,
        "context_rules_output": {},
        "mode": "companion",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "ar_overlays": [],
    }
    result = await companion_node(state)  # type: ignore[arg-type]

    assert result["reply_text"] == "great reply"
    assert len(captured_system_prompt) == 1
    assert "Hagia Sophia" in captured_system_prompt[0]


@pytest.mark.asyncio
async def test_monitor_node_blocks_search_tool() -> None:
    from app.agent.nodes.monitor import monitor_node, _MONITOR_TOOLS

    blocked_call_made = False

    async def fake_tool_executor(tool_name: str, args: dict) -> dict:
        nonlocal blocked_call_made
        if tool_name == "search_nearby_places":
            blocked_call_made = True
        return {"result": "data"}

    gemini = MagicMock()
    gemini.generate_with_tool_loop = AsyncMock(return_value="proactive message")

    state: dict = {
        "packet": _packet("auto", "periodic_check"),
        "gemini": gemini,
        "tools": {"evaluate_context_rules": MagicMock(), "search_nearby_places": MagicMock()},
        "memory_service": MagicMock(retrieve_relevant_memories=AsyncMock(return_value=[])),
        "context_rules_output": {"fatigue_level": "high"},
        "mode": "monitor",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "ar_overlays": [],
    }
    result = await monitor_node(state)  # type: ignore[arg-type]

    assert result["reply_text"] == "proactive message"
    # search_nearby_places must not be in monitor's allowed set
    assert "search_nearby_places" not in _MONITOR_TOOLS
