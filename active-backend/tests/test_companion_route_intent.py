"""
Tests for companion_node's safety-off route_intent contract.

When ``preferences.safety_routing == False``:
  * ``get_route_summary`` is intercepted — the real tool MUST NOT execute.
  * The destination is captured as ``route_intent`` on the returned state so
    the Flutter client can draw a plain (non-scored) Google route.
  * If the LLM forgets to call ``get_route_summary`` on a clearly route-like
    request, companion_node synthesises ``route_intent`` from the most
    recent Places tool result so the AR mini-map still gets a polyline.

When ``preferences.safety_routing == True`` (or absent):
  * ``get_route_summary`` is executed normally — no route_intent capture.
"""

from unittest.mock import AsyncMock, MagicMock

import pytest

from app.agent.nodes.companion import (
    _is_route_like_text,
    _lookup_place_name_for_coords,
    _synthesize_route_intent_from_tools,
    companion_node,
)
from app.agent.streaming_nodes import companion_stream
from app.models.streaming import AgentStreamEvent
from app.models.context_packet import ContextPacket


# ── Helpers ───────────────────────────────────────────────────────────────────


_BASE_PACKET: dict = {
    "user_id": "u1",
    "session_id": "s1",
    "request_id": "r1",
    "timestamp": "2026-01-01T00:00:00Z",
    "location": {"latitude": 41.0086, "longitude": 28.9802},
    "physical": {"time_of_day": "14:00"},
}


def _packet(
    text: str,
    *,
    safety_routing: bool | None = None,
    modality: str = "voice",
) -> ContextPacket:
    payload = dict(_BASE_PACKET)
    payload["input"] = {"modality": modality, "text": text}
    if safety_routing is not None:
        payload["preferences"] = {"safety_routing": safety_routing}
    return ContextPacket.model_validate(payload)


def _state(
    packet: ContextPacket,
    llm: object,
    tools: dict,
) -> dict:
    return {
        "packet": packet,
        "llm": llm,
        "tools": tools,
        "memory_service": MagicMock(
            retrieve_relevant_memories=AsyncMock(return_value=[])
        ),
        "context_rules_output": {},
        "user_profile": None,
        "location_name": "Sultanahmet, Istanbul",
        "mode": "companion",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "voice": None,
        "performance_prompt": None,
        "map_pins": [],
        "route_intent": None,
    }


async def _drain_stream(state: dict) -> dict:
    final_state: dict = {}
    events: list[AgentStreamEvent] = []
    async for event in companion_stream(state, final_state):  # type: ignore[arg-type]
        events.append(event)
    final_state["_events"] = events
    return final_state


# ── Pure helper functions ─────────────────────────────────────────────────────


def test_is_route_like_text_recognises_navigate_phrasing() -> None:
    assert _is_route_like_text("navigate me there")
    assert _is_route_like_text("can you take me to the Grand Bazaar?")
    assert _is_route_like_text("how do I get to Hagia Sophia from here?")
    assert _is_route_like_text("walk me to the cistern")
    assert _is_route_like_text("Heading to the bazaar — best route?")


def test_is_route_like_text_returns_false_for_chitchat() -> None:
    assert not _is_route_like_text("tell me about this neighborhood")
    assert not _is_route_like_text("any good cafes nearby?")
    assert not _is_route_like_text("")
    assert not _is_route_like_text(None)


def test_lookup_place_name_for_coords_matches_within_tolerance() -> None:
    tool_results = [
        {
            "tool": "search_nearby_places",
            "args": {},
            "result": {"results": [
                {"place_id": "X", "name": "Other Cafe", "latitude": 41.0, "longitude": 28.0},
                {"place_id": "Y", "name": "Grand Bazaar", "latitude": 41.0106, "longitude": 28.9680},
            ]},
        },
        {
            "tool": "get_place_details",
            "args": {"place_id": "Y"},
            "result": {"name": "Grand Bazaar", "latitude": 41.0106, "longitude": 28.9680},
        },
    ]
    name = _lookup_place_name_for_coords(tool_results, 41.0106, 28.9680)
    assert name == "Grand Bazaar"


def test_lookup_place_name_returns_none_when_no_match() -> None:
    tool_results = [
        {
            "tool": "get_place_details",
            "args": {"place_id": "Y"},
            "result": {"name": "Grand Bazaar", "latitude": 41.0106, "longitude": 28.9680},
        },
    ]
    assert _lookup_place_name_for_coords(tool_results, 50.0, 0.0) is None


def test_lookup_place_name_skips_error_results() -> None:
    tool_results = [
        {
            "tool": "get_place_details",
            "args": {"place_id": "Y"},
            "result": {"error": "place_not_found"},
        }
    ]
    assert _lookup_place_name_for_coords(tool_results, 41.0, 28.0) is None


def test_synthesize_picks_freshest_place_details_result() -> None:
    tool_results = [
        {
            "tool": "search_nearby_places",
            "args": {},
            "result": {"results": [
                {"place_id": "OLD", "name": "Old Spot", "latitude": 41.1, "longitude": 28.1},
            ]},
        },
        {
            "tool": "get_place_details",
            "args": {"place_id": "NEW"},
            "result": {"name": "Fresh Spot", "latitude": 41.2, "longitude": 28.2},
        },
    ]
    intent = _synthesize_route_intent_from_tools(
        tool_results, origin_lat=41.0, origin_lng=28.0
    )
    assert intent is not None
    assert intent["destination_name"] == "Fresh Spot"
    assert intent["destination_latitude"] == 41.2
    assert intent["destination_longitude"] == 28.2
    assert intent["origin_latitude"] == 41.0
    assert intent["origin_longitude"] == 28.0
    assert intent["travel_mode"] == "walk"


def test_synthesize_falls_back_to_search_top_hit() -> None:
    tool_results = [
        {
            "tool": "search_nearby_places",
            "args": {},
            "result": {"results": [
                {"place_id": "A", "name": "Top Match", "latitude": 41.05, "longitude": 28.95},
                {"place_id": "B", "name": "Runner-up", "latitude": 41.06, "longitude": 28.96},
            ]},
        },
    ]
    intent = _synthesize_route_intent_from_tools(
        tool_results, origin_lat=41.0, origin_lng=28.9
    )
    assert intent is not None
    assert intent["destination_name"] == "Top Match"


def test_synthesize_returns_none_when_no_place_results() -> None:
    tool_results = [
        {"tool": "evaluate_context_rules", "args": {}, "result": {"fatigue_level": "low"}},
    ]
    assert _synthesize_route_intent_from_tools(
        tool_results, origin_lat=41.0, origin_lng=28.0
    ) is None


# ── companion_node integration ───────────────────────────────────────────────


@pytest.mark.asyncio
async def test_companion_blocks_route_tool_when_safety_routing_disabled() -> None:
    """The real get_route_summary tool must NEVER execute on a safety-off
    turn — it only ever runs through the SafetyAgent pipeline."""
    real_route_tool = MagicMock()
    real_route_tool.execute = AsyncMock(return_value={"primary_route": {"safety_score": 99}})

    async def fake_generate(system_prompt, user_message, history, tool_executor, model_tier="quality"):
        await tool_executor("get_route_summary", {
            "destination_latitude": 41.013,
            "destination_longitude": 28.955,
            "origin_latitude": 41.0086,
            "origin_longitude": 28.9802,
            "mode": "walk",
        })
        return "Heading to the Grand Bazaar — about a 15 minute walk."

    llm = MagicMock()
    llm.generate_with_tool_loop = fake_generate

    state = _state(
        _packet("Take me to the Grand Bazaar", safety_routing=False),
        llm,
        {"get_route_summary": real_route_tool},
    )
    result = await companion_node(state)  # type: ignore[arg-type]

    real_route_tool.execute.assert_not_called()
    intent = result["route_intent"]
    assert intent is not None
    assert intent["destination_latitude"] == 41.013
    assert intent["destination_longitude"] == 28.955
    assert intent["origin_latitude"] == 41.0086
    assert intent["origin_longitude"] == 28.9802
    assert intent["travel_mode"] == "walk"
    # Tool was intercepted, not executed → no entry in tool_results.
    assert all(t["tool"] != "get_route_summary" for t in result["tool_results"])


@pytest.mark.asyncio
async def test_companion_stream_preserves_safety_off_route_intent() -> None:
    real_route_tool = MagicMock()
    real_route_tool.execute = AsyncMock(return_value={"primary_route": {"safety_score": 99}})

    async def fake_stream(system_prompt, user_message, history, tool_executor, model_tier="quality"):
        await tool_executor("get_route_summary", {
            "destination_latitude": 41.013,
            "destination_longitude": 28.955,
            "origin_latitude": 41.0086,
            "origin_longitude": 28.9802,
            "mode": "walk",
        })
        yield {"type": "text_delta", "text": "Heading to the Grand Bazaar. "}

    llm = MagicMock()
    llm.generate_with_tool_loop_stream = fake_stream

    state = _state(
        _packet("Take me to the Grand Bazaar", safety_routing=False),
        llm,
        {"get_route_summary": real_route_tool},
    )
    result = await _drain_stream(state)

    real_route_tool.execute.assert_not_called()
    intent = result["route_intent"]
    assert intent is not None
    assert intent["destination_latitude"] == 41.013
    assert intent["destination_longitude"] == 28.955
    assert any(e.event == "segment" for e in result["_events"])


@pytest.mark.asyncio
async def test_companion_falls_back_to_packet_origin_when_args_omit_it() -> None:
    """The Routes tool schema makes origin optional; when the LLM omits it
    the captured route_intent should default to the user's current location."""
    real_route_tool = MagicMock()
    real_route_tool.execute = AsyncMock()

    async def fake_generate(system_prompt, user_message, history, tool_executor, model_tier="quality"):
        await tool_executor("get_route_summary", {
            "destination_latitude": 41.05,
            "destination_longitude": 28.95,
        })
        return "On your way."

    llm = MagicMock()
    llm.generate_with_tool_loop = fake_generate

    state = _state(
        _packet("walk me there", safety_routing=False),
        llm,
        {"get_route_summary": real_route_tool},
    )
    result = await companion_node(state)  # type: ignore[arg-type]

    intent = result["route_intent"]
    assert intent is not None
    assert intent["origin_latitude"] == _BASE_PACKET["location"]["latitude"]
    assert intent["origin_longitude"] == _BASE_PACKET["location"]["longitude"]
    assert intent["travel_mode"] == "walk"


@pytest.mark.asyncio
async def test_companion_resolves_destination_name_from_prior_search() -> None:
    """When the LLM resolves a place via search_nearby_places before calling
    get_route_summary, the captured route_intent should carry that name."""
    search_tool = MagicMock()
    search_tool.execute = AsyncMock(return_value={
        "results": [
            {"place_id": "Y", "name": "Grand Bazaar", "latitude": 41.0106, "longitude": 28.9680},
        ],
    })
    real_route_tool = MagicMock()
    real_route_tool.execute = AsyncMock()

    async def fake_generate(system_prompt, user_message, history, tool_executor, model_tier="quality"):
        await tool_executor("search_nearby_places", {"query": "Grand Bazaar"})
        await tool_executor("get_route_summary", {
            "destination_latitude": 41.0106,
            "destination_longitude": 28.9680,
        })
        return "Heading there."

    llm = MagicMock()
    llm.generate_with_tool_loop = fake_generate

    state = _state(
        _packet("Take me to the Grand Bazaar", safety_routing=False),
        llm,
        {
            "search_nearby_places": search_tool,
            "get_route_summary": real_route_tool,
        },
    )
    result = await companion_node(state)  # type: ignore[arg-type]

    intent = result["route_intent"]
    assert intent is not None
    assert intent["destination_name"] == "Grand Bazaar"


@pytest.mark.asyncio
async def test_companion_synthesises_route_intent_when_llm_skips_route_tool() -> None:
    """Safety-net: route-like text + safety off + Places result available
    + LLM forgot get_route_summary → companion_node synthesises route_intent."""
    search_tool = MagicMock()
    search_tool.execute = AsyncMock(return_value={
        "results": [
            {"place_id": "Y", "name": "Galata Tower", "latitude": 41.0256, "longitude": 28.9744},
        ],
    })

    async def fake_generate(system_prompt, user_message, history, tool_executor, model_tier="quality"):
        await tool_executor("search_nearby_places", {"query": "Galata Tower"})
        return "Galata Tower is just up the hill — gorgeous views from the top."

    llm = MagicMock()
    llm.generate_with_tool_loop = fake_generate

    state = _state(
        _packet("How do I get to Galata Tower?", safety_routing=False),
        llm,
        {"search_nearby_places": search_tool},
    )
    result = await companion_node(state)  # type: ignore[arg-type]

    intent = result["route_intent"]
    assert intent is not None
    assert intent["destination_name"] == "Galata Tower"
    assert intent["destination_latitude"] == 41.0256
    assert intent["destination_longitude"] == 28.9744


@pytest.mark.asyncio
async def test_companion_does_not_synthesise_for_non_route_text() -> None:
    """Don't surprise the user with a route on a recommendation/info turn —
    the synthesis fallback only fires for clearly route-like asks."""
    search_tool = MagicMock()
    search_tool.execute = AsyncMock(return_value={
        "results": [
            {"place_id": "Y", "name": "Coffee Shop", "latitude": 41.05, "longitude": 28.95},
        ],
    })

    async def fake_generate(system_prompt, user_message, history, tool_executor, model_tier="quality"):
        await tool_executor("search_nearby_places", {"query": "coffee"})
        return "Try this cozy spot two blocks away."

    llm = MagicMock()
    llm.generate_with_tool_loop = fake_generate

    state = _state(
        _packet("Any cozy coffee spots nearby?", safety_routing=False),
        llm,
        {"search_nearby_places": search_tool},
    )
    result = await companion_node(state)  # type: ignore[arg-type]

    assert result["route_intent"] is None


@pytest.mark.asyncio
async def test_companion_executes_route_tool_when_safety_routing_enabled() -> None:
    """Toggle ON: companion does NOT intercept; the real route tool runs and
    no route_intent is emitted (route_data is the safety-on contract)."""
    captured_args: dict = {}

    async def fake_route_execute(args: dict) -> dict:
        captured_args.update(args)
        return {"primary_route": {"safety_score": 80}}

    real_route_tool = MagicMock()
    real_route_tool.execute = AsyncMock(side_effect=fake_route_execute)

    async def fake_generate(system_prompt, user_message, history, tool_executor, model_tier="quality"):
        await tool_executor("get_route_summary", {
            "destination_latitude": 41.013,
            "destination_longitude": 28.955,
        })
        return "Walking there now."

    llm = MagicMock()
    llm.generate_with_tool_loop = fake_generate

    # safety_routing=True
    state = _state(
        _packet("Take me to the Grand Bazaar", safety_routing=True),
        llm,
        {"get_route_summary": real_route_tool},
    )
    result = await companion_node(state)  # type: ignore[arg-type]

    real_route_tool.execute.assert_awaited_once()
    assert captured_args["destination_latitude"] == 41.013
    assert result["route_intent"] is None
    # The executed route call IS recorded in tool_results.
    assert any(t["tool"] == "get_route_summary" for t in result["tool_results"])


@pytest.mark.asyncio
async def test_companion_executes_route_tool_when_preferences_absent() -> None:
    """preferences=None must default to safety-on (Phase C contract)."""
    real_route_tool = MagicMock()
    real_route_tool.execute = AsyncMock(return_value={"primary_route": {}})

    async def fake_generate(system_prompt, user_message, history, tool_executor, model_tier="quality"):
        await tool_executor("get_route_summary", {
            "destination_latitude": 41.0,
            "destination_longitude": 28.9,
        })
        return "ok"

    llm = MagicMock()
    llm.generate_with_tool_loop = fake_generate

    state = _state(
        _packet("walk me there"),  # no safety_routing override → preferences=None
        llm,
        {"get_route_summary": real_route_tool},
    )
    result = await companion_node(state)  # type: ignore[arg-type]

    real_route_tool.execute.assert_awaited_once()
    assert result["route_intent"] is None


@pytest.mark.asyncio
async def test_companion_user_message_includes_origin_coordinates() -> None:
    """Companion mode must inject [USER CURRENT COORDINATES] into the user
    message so the LLM has a clean copy to forward into get_route_summary args
    — same pattern safety_node uses."""
    captured: dict[str, str] = {}

    async def fake_generate(system_prompt, user_message, history, tool_executor, model_tier="quality"):
        captured["system"] = system_prompt
        captured["user"] = user_message
        return "ok"

    llm = MagicMock()
    llm.generate_with_tool_loop = fake_generate

    state = _state(_packet("any tips?", safety_routing=False), llm, {})
    await companion_node(state)  # type: ignore[arg-type]

    assert "[USER CURRENT COORDINATES]" in captured["user"]
    assert "origin_latitude: 41.0086" in captured["user"]
    assert "origin_longitude: 28.9802" in captured["user"]
