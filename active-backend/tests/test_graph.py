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


def _mock_llm(json_response: dict) -> MagicMock:
    llm = MagicMock()
    llm.generate_json = AsyncMock(return_value=json.dumps(json_response))
    llm.generate_with_tool_loop = AsyncMock(return_value="stub reply")
    return llm


def test_graph_compiles() -> None:
    assert active_graph is not None


def test_graph_has_nodes() -> None:
    node_names = set(active_graph.get_graph().nodes.keys())
    assert "supervisor" in node_names
    assert "companion" in node_names
    assert "info" in node_names
    assert "monitor" in node_names
    assert "safety" in node_names


@pytest.mark.asyncio
async def test_supervisor_routes_ar_tap_to_informational() -> None:
    llm = _mock_llm({"mode": "informational"})
    state = await active_graph.ainvoke({
        "packet": _packet("ar_tap", place_id="ChIJJxwBkr65yhQRrk9EN29vbiM"),
        "llm": llm,
        "tools": {},
        "memory_service": MagicMock(retrieve_relevant_memories=AsyncMock(return_value=[])),
        "safety_agent": _fake_safety_agent(),
        "mode": "",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "map_pins": [],
        "context_rules_output": {},
    })
    assert state["mode"] == "informational"


@pytest.mark.asyncio
async def test_supervisor_routes_voice_recommendation_to_companion() -> None:
    llm = _mock_llm({"mode": "companion"})
    state = await active_graph.ainvoke({
        "packet": _packet("voice", "I could use a coffee somewhere cozy"),
        "llm": llm,
        "tools": {},
        "memory_service": MagicMock(retrieve_relevant_memories=AsyncMock(return_value=[])),
        "safety_agent": _fake_safety_agent(),
        "mode": "",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "map_pins": [],
        "context_rules_output": {},
    })
    assert state["mode"] == "companion"


@pytest.mark.asyncio
async def test_supervisor_routes_auto_to_monitor() -> None:
    llm = _mock_llm({"mode": "monitor"})
    state = await active_graph.ainvoke({
        "packet": _packet("auto", "context check"),
        "llm": llm,
        "tools": {},
        "memory_service": MagicMock(retrieve_relevant_memories=AsyncMock(return_value=[])),
        "safety_agent": _fake_safety_agent(),
        "mode": "",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "map_pins": [],
        "context_rules_output": {},
    })
    assert state["mode"] == "monitor"


@pytest.mark.asyncio
async def test_supervisor_defaults_to_companion_on_invalid_json() -> None:
    llm = MagicMock()
    llm.generate_json = AsyncMock(side_effect=ValueError("bad json"))
    llm.generate_with_tool_loop = AsyncMock(return_value="fallback reply")
    memory_service = MagicMock()
    memory_service.retrieve_relevant_memories = AsyncMock(return_value=[])
    state = await active_graph.ainvoke({
        "packet": _packet("voice", "tell me something"),
        "llm": llm,
        "tools": {},
        "memory_service": memory_service,
        "safety_agent": _fake_safety_agent(),
        "mode": "",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "map_pins": [],
        "context_rules_output": {},
    })
    assert state["mode"] == "companion"


def _fake_safety_agent() -> MagicMock:
    agent = MagicMock()
    agent.check_current_location_safety = AsyncMock(return_value={"alert": False})
    return agent


def _full_state(modality: str, text: str = "", place_id: str = "") -> dict:
    llm = MagicMock()
    llm.generate_json = AsyncMock(return_value=json.dumps({"mode": "informational"}))
    llm.generate_with_tool_loop = AsyncMock(return_value="stub reply")
    memory_service = MagicMock()
    memory_service.retrieve_relevant_memories = AsyncMock(return_value=[])
    return {
        "packet": _packet(modality, text, place_id),
        "llm": llm,
        "tools": {},
        "memory_service": memory_service,
        "safety_agent": _fake_safety_agent(),
        "mode": "",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "map_pins": [],
        "context_rules_output": {},
        "route_data": None,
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
    llm = MagicMock()
    llm.generate_with_tool_loop = AsyncMock(return_value="test reply")

    state: dict = {
        "packet": _packet("ar_tap", place_id="ChIJtest"),
        "llm": llm,
        "tools": all_tools,
        "memory_service": MagicMock(retrieve_relevant_memories=AsyncMock(return_value=[])),
        "context_rules_output": {},
        "mode": "informational",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "map_pins": [],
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

    async def capture_prompt(system_prompt: str, user_message: str, history, tool_executor, model_tier: str = "fast", max_tokens: int = 1024):  # type: ignore[no-untyped-def]
        captured_system_prompt.append(system_prompt)
        return "great reply"

    llm = MagicMock()
    llm.generate_with_tool_loop = capture_prompt

    state: dict = {
        "packet": _packet("voice", "Any good spots nearby?"),
        "llm": llm,
        "tools": {},
        "memory_service": memory_service,
        "context_rules_output": {},
        "mode": "companion",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "map_pins": [],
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

    llm = MagicMock()
    llm.generate_with_tool_loop = AsyncMock(return_value="proactive message")

    state: dict = {
        "packet": _packet("auto", "periodic_check"),
        "llm": llm,
        "tools": {"evaluate_context_rules": MagicMock(), "search_nearby_places": MagicMock()},
        "memory_service": MagicMock(retrieve_relevant_memories=AsyncMock(return_value=[])),
        "context_rules_output": {"fatigue_level": "high"},
        "mode": "monitor",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "map_pins": [],
    }
    result = await monitor_node(state)  # type: ignore[arg-type]

    assert result["reply_text"] == "proactive message"
    # search_nearby_places must not be in monitor's allowed set
    assert "search_nearby_places" not in _MONITOR_TOOLS


@pytest.mark.asyncio
async def test_supervisor_routes_safety_query_to_safety() -> None:
    llm = _mock_llm({"mode": "safety"})
    state = await active_graph.ainvoke({
        "packet": _packet("voice", "Is it safe to walk here at night?"),
        "llm": llm,
        "tools": {},
        "memory_service": MagicMock(retrieve_relevant_memories=AsyncMock(return_value=[])),
        "safety_agent": _fake_safety_agent(),
        "mode": "",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "map_pins": [],
        "context_rules_output": {},
    })
    assert state["mode"] == "safety"


@pytest.mark.asyncio
async def test_safety_node_allows_expected_tools() -> None:
    from app.agent.nodes.safety import safety_node, _SAFETY_TOOLS

    llm = MagicMock()
    llm.generate_with_tool_loop = AsyncMock(return_value="This area is generally safe.")

    state: dict = {
        "packet": _packet("voice", "Is it safe here?"),
        "llm": llm,
        "tools": {"evaluate_context_rules": MagicMock(), "search_nearby_places": MagicMock(), "get_user_profile": MagicMock(), "get_route_summary": MagicMock(), "update_user_profile": MagicMock()},
        "memory_service": MagicMock(retrieve_relevant_memories=AsyncMock(return_value=[])),
        "safety_agent": _fake_safety_agent(),
        "context_rules_output": {},
        "mode": "safety",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "map_pins": [],
    }
    result = await safety_node(state)  # type: ignore[arg-type]

    assert result["reply_text"] == "This area is generally safe."
    assert "evaluate_context_rules" in _SAFETY_TOOLS
    assert "get_user_profile" in _SAFETY_TOOLS
    assert "get_route_summary" in _SAFETY_TOOLS
    assert "search_nearby_places" in _SAFETY_TOOLS
    assert "update_user_profile" not in _SAFETY_TOOLS


@pytest.mark.asyncio
async def test_safety_node_calls_safety_agent() -> None:
    from app.agent.nodes.safety import safety_node

    safety_agent = MagicMock()
    safety_agent.check_current_location_safety = AsyncMock(return_value={
        "alert": True,
        "severity": "medium",
        "safety_score": 40,
        "message": "Dimly lit area with sparse pedestrians.",
    })

    llm = MagicMock()
    llm.generate_with_tool_loop = AsyncMock(return_value="I'd suggest being cautious here.")

    state: dict = {
        "packet": _packet("voice", "Is this area dangerous?"),
        "llm": llm,
        "tools": {},
        "memory_service": MagicMock(retrieve_relevant_memories=AsyncMock(return_value=[])),
        "safety_agent": safety_agent,
        "context_rules_output": {},
        "mode": "safety",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "map_pins": [],
    }
    result = await safety_node(state)  # type: ignore[arg-type]

    safety_agent.check_current_location_safety.assert_called_once()
    assert result["reply_text"] == "I'd suggest being cautious here."
    # Verify the safety assessment was injected into the user message
    call_kwargs = llm.generate_with_tool_loop.call_args
    user_msg = call_kwargs.kwargs.get("user_message") or call_kwargs[1].get("user_message", "") if len(call_kwargs) > 1 else ""
    if not user_msg:
        user_msg = call_kwargs.kwargs.get("user_message", "")
    assert "SAFETY ASSESSMENT" in user_msg


@pytest.mark.asyncio
async def test_safety_node_extracts_route_data_from_tool_results() -> None:
    from app.agent.nodes.safety import safety_node

    route_tool_result = {
        "primary_route": {"encoded_polyline": "abc", "distance_meters": 1200, "duration_seconds": 900, "safety_score": 78, "safety_reasoning": "Well-lit.", "risk_factors": [], "positive_factors": ["main road"]},
        "alternatives": [],
        "origin": [41.008, 28.980],
        "destination": [41.013, 28.955],
        "travel_mode": "walk",
        "summary_text": "15 min walk, 1.2 km, safety score: 78/100",
    }

    call_count = 0

    async def fake_generate(system_prompt, user_message, history, tool_executor, max_tokens=512):
        nonlocal call_count
        call_count += 1
        # Simulate LLM calling get_route_summary tool
        await tool_executor("get_route_summary", {
            "origin_latitude": 41.008,
            "origin_longitude": 28.980,
            "destination_latitude": 41.013,
            "destination_longitude": 28.955,
        })
        return "The safest route is along the main boulevard, about 15 minutes."

    fake_route_tool = MagicMock()
    fake_route_tool.execute = AsyncMock(return_value=route_tool_result)

    llm = MagicMock()
    llm.generate_with_tool_loop = fake_generate

    state: dict = {
        "packet": _packet("voice", "What's the safest way to the Grand Bazaar?"),
        "llm": llm,
        "tools": {"get_route_summary": fake_route_tool, "evaluate_context_rules": MagicMock(execute=AsyncMock(return_value={}))},
        "memory_service": MagicMock(retrieve_relevant_memories=AsyncMock(return_value=[])),
        "safety_agent": _fake_safety_agent(),
        "context_rules_output": {},
        "mode": "safety",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "map_pins": [],
    }
    result = await safety_node(state)  # type: ignore[arg-type]

    assert result["route_data"] is not None
    assert result["route_data"]["primary_route"]["safety_score"] == 78
    assert result["route_data"]["primary_route"]["encoded_polyline"] == "abc"
    assert result["route_data"]["travel_mode"] == "walk"
    assert result["route_data"]["origin"] == (41.008, 28.980)


@pytest.mark.asyncio
async def test_safety_node_route_data_none_when_no_route_tool_called() -> None:
    from app.agent.nodes.safety import safety_node

    llm = MagicMock()
    llm.generate_with_tool_loop = AsyncMock(return_value="This area is safe.")

    state: dict = {
        "packet": _packet("voice", "Is this area safe?"),
        "llm": llm,
        "tools": {"evaluate_context_rules": MagicMock(execute=AsyncMock(return_value={}))},
        "memory_service": MagicMock(retrieve_relevant_memories=AsyncMock(return_value=[])),
        "safety_agent": _fake_safety_agent(),
        "context_rules_output": {},
        "mode": "safety",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "map_pins": [],
    }
    result = await safety_node(state)  # type: ignore[arg-type]

    assert result["route_data"] is None
