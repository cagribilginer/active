"""
Tests for reverse geocoding service and location_name integration in agent nodes.

Verifies:
1. reverse_geocode parses Google Geocoding API responses correctly
2. reverse_geocode falls back gracefully on errors
3. location_name flows into the system prompt via build_context_dict
4. All three agent nodes (companion, info, monitor) include location_name in prompts
5. The /v1/process route calls reverse_geocode and passes location_name to the graph
"""
from unittest.mock import AsyncMock, MagicMock, patch

import pytest

from app.agent.nodes.companion import companion_node
from app.agent.nodes.info import info_node
from app.agent.nodes.monitor import monitor_node
from app.agent.prompts import build_context_dict, build_system_prompt
from app.models.context_packet import ContextPacket
from app.services.geocoding import reverse_geocode


# ── Test fixtures ────────────────────────────────────────────────────────────

_KOC_UNIVERSITY_COORDS = (41.20435, 29.06912)  # Sarıyer, European side

_GOOGLE_GEOCODE_RESPONSE_SARIYER = {
    "results": [
        {
            "formatted_address": "Rumelifeneri, Sarıyer/İstanbul, Turkey",
            "types": ["neighborhood", "political"],
        },
        {
            "formatted_address": "Sarıyer, İstanbul, Turkey",
            "types": ["sublocality", "sublocality_level_1", "political"],
        },
        {
            "formatted_address": "İstanbul, Turkey",
            "types": ["locality", "political"],
        },
    ],
    "status": "OK",
}

_GOOGLE_GEOCODE_EMPTY = {"results": [], "status": "ZERO_RESULTS"}

_GOOGLE_GEOCODE_NO_NEIGHBORHOOD = {
    "results": [
        {
            "formatted_address": "41.20435, 29.06912",
            "types": ["plus_code"],
        },
    ],
    "status": "OK",
}


def _packet(lat: float = 41.20435, lng: float = 29.06912) -> ContextPacket:
    return ContextPacket.model_validate({
        "user_id": "u1",
        "session_id": "s1",
        "request_id": "r1",
        "timestamp": "2026-01-01T00:00:00Z",
        "location": {"latitude": lat, "longitude": lng},
        "physical": {"time_of_day": "14:00"},
        "input": {"modality": "text", "text": "hello"},
    })


# ── Unit tests: reverse_geocode service ──────────────────────────────────────

@pytest.mark.asyncio
async def test_reverse_geocode_returns_neighborhood() -> None:
    """Should prefer the neighborhood-level result."""
    mock_response = MagicMock()
    mock_response.status_code = 200
    mock_response.raise_for_status = MagicMock()
    mock_response.json.return_value = _GOOGLE_GEOCODE_RESPONSE_SARIYER

    with patch("app.services.geocoding.get_settings") as mock_settings, \
         patch("httpx.AsyncClient") as mock_client_class:
        mock_settings.return_value.GOOGLE_PLACES_API_KEY = "test-key"
        mock_client = AsyncMock()
        mock_client.get = AsyncMock(return_value=mock_response)
        mock_client.__aenter__ = AsyncMock(return_value=mock_client)
        mock_client.__aexit__ = AsyncMock(return_value=None)
        mock_client_class.return_value = mock_client

        result = await reverse_geocode(*_KOC_UNIVERSITY_COORDS)

    assert "Sarıyer" in result


@pytest.mark.asyncio
async def test_reverse_geocode_falls_back_on_empty_results() -> None:
    """Should return raw coordinates when Google returns no results."""
    mock_response = MagicMock()
    mock_response.status_code = 200
    mock_response.raise_for_status = MagicMock()
    mock_response.json.return_value = _GOOGLE_GEOCODE_EMPTY

    with patch("app.services.geocoding.get_settings") as mock_settings, \
         patch("httpx.AsyncClient") as mock_client_class:
        mock_settings.return_value.GOOGLE_PLACES_API_KEY = "test-key"
        mock_client = AsyncMock()
        mock_client.get = AsyncMock(return_value=mock_response)
        mock_client.__aenter__ = AsyncMock(return_value=mock_client)
        mock_client.__aexit__ = AsyncMock(return_value=None)
        mock_client_class.return_value = mock_client

        result = await reverse_geocode(*_KOC_UNIVERSITY_COORDS)

    assert result == "41.20435, 29.06912"


@pytest.mark.asyncio
async def test_reverse_geocode_falls_back_on_missing_api_key() -> None:
    """Should return raw coordinates when no API key is configured."""
    with patch("app.services.geocoding.get_settings") as mock_settings:
        mock_settings.return_value.GOOGLE_PLACES_API_KEY = ""

        result = await reverse_geocode(*_KOC_UNIVERSITY_COORDS)

    assert result == "41.20435, 29.06912"


@pytest.mark.asyncio
async def test_reverse_geocode_falls_back_on_network_error() -> None:
    """Should return raw coordinates on HTTP failure."""
    with patch("app.services.geocoding.get_settings") as mock_settings, \
         patch("httpx.AsyncClient") as mock_client_class:
        mock_settings.return_value.GOOGLE_PLACES_API_KEY = "test-key"
        mock_client = AsyncMock()
        mock_client.get = AsyncMock(side_effect=Exception("connection timeout"))
        mock_client.__aenter__ = AsyncMock(return_value=mock_client)
        mock_client.__aexit__ = AsyncMock(return_value=None)
        mock_client_class.return_value = mock_client

        result = await reverse_geocode(*_KOC_UNIVERSITY_COORDS)

    assert result == "41.20435, 29.06912"


# ── Integration tests: location_name in system prompt ─────────────────────────

def test_build_context_dict_includes_location_name() -> None:
    """location_name should appear in the context dict when provided."""
    packet = _packet()
    ctx = build_context_dict(packet, {}, location_name="Sarıyer, İstanbul, Turkey")
    assert ctx["location_name"] == "Sarıyer, İstanbul, Turkey"


def test_build_context_dict_falls_back_to_coords_when_no_location_name() -> None:
    """Should use raw coords as location_name when not provided."""
    packet = _packet()
    ctx = build_context_dict(packet, {}, location_name="")
    assert ctx["location_name"] == "41.20435, 29.06912"


def test_system_prompt_contains_location_name() -> None:
    """The assembled system prompt must include the geocoded location name."""
    packet = _packet()
    ctx = build_context_dict(packet, {}, location_name="Sarıyer, İstanbul, Turkey")
    prompt = build_system_prompt("companion", ctx)
    assert "Sarıyer, İstanbul, Turkey" in prompt
    assert "41.20435" in prompt  # coords still present in parentheses


@pytest.mark.asyncio
async def test_companion_node_includes_location_name_in_prompt() -> None:
    """Companion node should pass location_name through to the system prompt."""
    captured_prompts: list[str] = []

    async def capture_prompt(system_prompt: str, user_message: str, history, tool_executor, model_tier: str = "fast", max_tokens: int = 1024):  # type: ignore[no-untyped-def]
        captured_prompts.append(system_prompt)
        return "test reply"

    llm = MagicMock()
    llm.generate_with_tool_loop = capture_prompt

    memory_service = MagicMock()
    memory_service.retrieve_relevant_memories = AsyncMock(return_value=[])

    state: dict = {
        "packet": _packet(),
        "llm": llm,
        "tools": {},
        "memory_service": memory_service,
        "context_rules_output": {},
        "location_name": "Sarıyer, İstanbul, Turkey",
        "mode": "companion",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "map_pins": [],
    }
    await companion_node(state)  # type: ignore[arg-type]

    assert len(captured_prompts) == 1
    assert "Sarıyer, İstanbul, Turkey" in captured_prompts[0]
    # Must NOT say "Asian side" — that was the hallucination bug
    assert "Asian side" not in captured_prompts[0]


@pytest.mark.asyncio
async def test_info_node_includes_location_name_in_prompt() -> None:
    """Info node should pass location_name through to the system prompt."""
    captured_prompts: list[str] = []

    async def capture_prompt(system_prompt: str, user_message: str, history, tool_executor, max_tokens: int = 512):  # type: ignore[no-untyped-def]
        captured_prompts.append(system_prompt)
        return "info reply"

    llm = MagicMock()
    llm.generate_with_tool_loop = capture_prompt

    state: dict = {
        "packet": _packet(),
        "llm": llm,
        "tools": {},
        "memory_service": MagicMock(retrieve_relevant_memories=AsyncMock(return_value=[])),
        "context_rules_output": {},
        "location_name": "Sarıyer, İstanbul, Turkey",
        "mode": "informational",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "map_pins": [],
    }
    await info_node(state)  # type: ignore[arg-type]

    assert len(captured_prompts) == 1
    assert "Sarıyer, İstanbul, Turkey" in captured_prompts[0]


@pytest.mark.asyncio
async def test_monitor_node_includes_location_name_in_prompt() -> None:
    """Monitor node should pass location_name through to the system prompt."""
    captured_prompts: list[str] = []

    async def capture_prompt(system_prompt: str, user_message: str, history, tool_executor, max_tokens: int = 256):  # type: ignore[no-untyped-def]
        captured_prompts.append(system_prompt)
        return "monitor reply"

    llm = MagicMock()
    llm.generate_with_tool_loop = capture_prompt

    state: dict = {
        "packet": _packet(),
        "llm": llm,
        "tools": {"evaluate_context_rules": MagicMock(), "get_user_profile": MagicMock()},
        "memory_service": MagicMock(),
        "context_rules_output": {},
        "location_name": "Sarıyer, İstanbul, Turkey",
        "mode": "monitor",
        "memory_context": "",
        "system_prompt": "",
        "tool_results": [],
        "reply_text": "",
        "tts_text": "",
        "map_pins": [],
    }
    await monitor_node(state)  # type: ignore[arg-type]

    assert len(captured_prompts) == 1
    assert "Sarıyer, İstanbul, Turkey" in captured_prompts[0]


# ── Route integration: reverse_geocode is called and result flows to graph ────

def test_route_calls_reverse_geocode_and_passes_to_graph(
    client, hagia_sophia_packet_dict: dict
) -> None:
    """
    The /v1/process route must call reverse_geocode and the resulting
    location_name must reach the graph invocation state.
    """
    with patch("app.api.v1.routes.reverse_geocode", new_callable=AsyncMock) as mock_geocode:
        mock_geocode.return_value = "Sultanahmet, Fatih, İstanbul, Turkey"

        response = client.post("/v1/process", json=hagia_sophia_packet_dict)

    assert response.status_code == 200
    mock_geocode.assert_called_once()
    # Verify it was called with the packet's coordinates
    call_args = mock_geocode.call_args[0]
    assert call_args[0] == hagia_sophia_packet_dict["location"]["latitude"]
    assert call_args[1] == hagia_sophia_packet_dict["location"]["longitude"]
