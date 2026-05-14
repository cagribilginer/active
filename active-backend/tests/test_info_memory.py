"""
Tests for info-node cross-session Qdrant memory (Phase 2).

Verifies that:
1. A seeded memory summary is injected into the info system prompt.
2. When memory service returns nothing, the prompt shows "none".
3. Memory retrieval errors are swallowed gracefully (node still responds).
"""
from unittest.mock import AsyncMock, MagicMock

import pytest

from app.agent.nodes.info import info_node
from app.models.context_packet import ContextPacket

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

_BASE_PACKET_DATA = {
    "user_id": "u1",
    "session_id": "s1",
    "request_id": "r1",
    "timestamp": "2026-01-01T00:00:00Z",
    "input": {"modality": "text", "text": "Tell me about the Hagia Sophia"},
    "location": {"latitude": 41.0084, "longitude": 28.9802},
    "physical": {"time_of_day": "14:00"},
}


class _SeededMemoryService:
    """Returns a fixed list of summaries — simulates a warm Qdrant hit."""

    def __init__(self, summaries: list[str]) -> None:
        self._summaries = summaries

    async def retrieve_relevant_memories(
        self, user_id: str, query: str, top_k: int = 3
    ) -> list[str]:
        return self._summaries[:top_k]

    async def store_session_memory(
        self, user_id: str, session_id: str, summary: str
    ) -> None:
        pass


class _FailingMemoryService:
    """Always raises — simulates a Qdrant outage."""

    async def retrieve_relevant_memories(
        self, user_id: str, query: str, top_k: int = 3
    ) -> list[str]:
        raise RuntimeError("Qdrant unreachable")

    async def store_session_memory(
        self, user_id: str, session_id: str, summary: str
    ) -> None:
        pass


def _make_state(memory_service: object) -> dict:
    captured: list[str] = []

    async def _fake_generate(
        system_prompt: str,
        user_message: str,
        history: list[dict] | None,
        tool_executor: object,
        max_tokens: int = 512,
    ) -> str:
        captured.append(system_prompt)
        return "The Hagia Sophia was built in 537 AD as a cathedral."

    llm = MagicMock()
    llm.generate_with_tool_loop = _fake_generate

    return {
        "packet": ContextPacket.model_validate(_BASE_PACKET_DATA),
        "llm": llm,
        "tools": {},
        "memory_service": memory_service,
        "context_rules_output": {},
        "location_name": "Sultanahmet, Istanbul",
        "user_profile": None,
        "_captured": captured,
    }


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

@pytest.mark.asyncio
async def test_info_node_injects_memory_into_system_prompt() -> None:
    """A seeded summary must appear verbatim in the rendered system prompt."""
    summary = "User visited Hagia Sophia last month and loved the Byzantine mosaics."
    state = _make_state(_SeededMemoryService([summary]))

    result = await info_node(state)

    captured = state["_captured"]
    assert len(captured) == 1, "Expected exactly one LLM call"
    assert summary in captured[0], "Memory summary not found in system prompt"
    assert result["memory_context"] == f"1. {summary}"


@pytest.mark.asyncio
async def test_info_node_multiple_memories_numbered() -> None:
    """Multiple summaries are numbered 1. / 2. in the prompt."""
    summaries = [
        "User asked about Ottoman architecture.",
        "User preferred shorter walking distances.",
    ]
    state = _make_state(_SeededMemoryService(summaries))

    result = await info_node(state)

    captured = state["_captured"]
    assert "1. " + summaries[0] in captured[0]
    assert "2. " + summaries[1] in captured[0]
    assert result["memory_context"].startswith("1. ")


@pytest.mark.asyncio
async def test_info_node_no_memory_shows_none_in_prompt() -> None:
    """When memory service returns nothing, prompt shows 'none'."""
    state = _make_state(_SeededMemoryService([]))

    result = await info_node(state)

    captured = state["_captured"]
    assert "Relevant memories from past sessions: none" in captured[0]
    assert result["memory_context"] == "none"


@pytest.mark.asyncio
async def test_info_node_memory_failure_is_swallowed() -> None:
    """A Qdrant outage must not crash the node — it should fall back to 'none'."""
    state = _make_state(_FailingMemoryService())

    result = await info_node(state)

    assert result["reply_text"] != "", "Node must still return a reply on memory failure"
    assert result["memory_context"] == "none"
