"""
Tests for monitor-node sentinel suppression.

The monitor LLM returns __no_message__ to signal "nothing worth saying".
Two failure modes exist that the naïve equality check misses:

1. Prose-wrapped sentinel — LLM returns "Nothing to say. __no_message__"
   instead of the bare token.  reply_text.strip() != sentinel → leaks through.

2. TTS-cleaning corruption — clean_for_tts() applies the italic regex
   _{1,2}([^_]+)_{1,2} to the raw sentinel, transforming it to "nomessage__."
   so tts_text.strip() never equals the sentinel.

Both are covered by checking NO_MESSAGE_SENTINEL in raw_reply (pre-cleaning).
"""
from unittest.mock import AsyncMock, MagicMock

import pytest

from app.agent.nodes.monitor import monitor_node, NO_MESSAGE_SENTINEL
from app.agent.runner import clean_for_tts
from app.models.context_packet import ContextPacket

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

_BASE_PACKET_DATA = {
    "user_id": "u1",
    "session_id": "s1",
    "request_id": "r1",
    "timestamp": "2026-01-01T00:00:00Z",
    "input": {"modality": "auto", "text": "__monitor__"},
    "location": {"latitude": 41.0, "longitude": 28.9},
    "physical": {"time_of_day": "14:00"},
}


def _make_state(llm_reply: str) -> dict:
    llm = MagicMock()
    llm.generate_with_tool_loop = AsyncMock(return_value=llm_reply)
    return {
        "packet": ContextPacket.model_validate(_BASE_PACKET_DATA),
        "llm": llm,
        "tools": {},
        "context_rules_output": {},
        "location_name": "",
        "user_profile": None,
    }


# ---------------------------------------------------------------------------
# Suppression tests
# ---------------------------------------------------------------------------

@pytest.mark.asyncio
async def test_suppress_bare_sentinel() -> None:
    """Exact __no_message__ must suppress."""
    result = await monitor_node(_make_state(NO_MESSAGE_SENTINEL))

    assert result["suppress"] is True
    assert result["reply_text"] == ""
    assert result["tts_text"] == ""
    assert result["map_pins"] == []


@pytest.mark.asyncio
async def test_suppress_sentinel_with_whitespace() -> None:
    """Sentinel with surrounding whitespace must suppress."""
    result = await monitor_node(_make_state(f"  {NO_MESSAGE_SENTINEL}  \n"))

    assert result["suppress"] is True
    assert result["reply_text"] == ""


@pytest.mark.asyncio
async def test_suppress_sentinel_in_prose() -> None:
    """Sentinel buried in a prose sentence must still suppress (failure mode 1)."""
    result = await monitor_node(
        _make_state(f"Nothing actionable right now. {NO_MESSAGE_SENTINEL}")
    )

    assert result["suppress"] is True
    assert result["reply_text"] == ""


@pytest.mark.asyncio
async def test_suppress_sentinel_json_wrapped() -> None:
    """Sentinel inside a JSON object (LLM ignoring the plain-text instruction) must suppress."""
    import json
    payload = json.dumps({"reply_text": NO_MESSAGE_SENTINEL, "tts_text": NO_MESSAGE_SENTINEL})
    result = await monitor_node(_make_state(payload))

    assert result["suppress"] is True
    assert result["reply_text"] == ""


@pytest.mark.asyncio
async def test_no_suppress_real_reply() -> None:
    """A genuine monitor message must NOT be suppressed."""
    result = await monitor_node(
        _make_state("Your battery is at 8% — consider finding a charging spot soon.")
    )

    assert result["suppress"] is False
    assert result["reply_text"] != ""


# ---------------------------------------------------------------------------
# Regression: clean_for_tts corrupts the sentinel (failure mode 2)
# ---------------------------------------------------------------------------

def test_clean_for_tts_corrupts_sentinel() -> None:
    """Documents that clean_for_tts transforms __no_message__ via the italic regex.

    This is why the tts_text equality check alone is insufficient — the raw_reply
    check in monitor_node is the reliable gate.
    """
    cleaned = clean_for_tts(NO_MESSAGE_SENTINEL)
    assert cleaned != NO_MESSAGE_SENTINEL, (
        "clean_for_tts no longer corrupts the sentinel — "
        "the raw_reply check in monitor_node may now be redundant, but is still safe."
    )
