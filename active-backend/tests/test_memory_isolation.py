"""
Cross-user memory isolation contract tests for ``MemoryService``.

These tests pin the per-user filtering invariant: ``retrieve_relevant_memories``
must ONLY return memories whose payload ``user_id`` matches the requesting
identity, regardless of vector similarity. Qdrant is not running in CI, so
we install an in-memory ``AsyncQdrantClient`` fake and assert both:

  1. The filter passed to ``query_points`` is the right shape
     (``Filter(must=[FieldCondition(key="user_id", match=...)])``).
  2. Behaviour is correct end-to-end when the fake applies that filter.
"""
from __future__ import annotations

from typing import Any
from unittest.mock import AsyncMock, patch

import pytest
from qdrant_client.models import FieldCondition, Filter, MatchValue

from app.services.memory_service import MemoryService


# ── In-memory fake Qdrant ─────────────────────────────────────────────────────


class _Hit:
    """Mimics qdrant_client.models.ScoredPoint enough for MemoryService."""

    def __init__(self, payload: dict[str, Any]) -> None:
        self.payload = payload


class _QueryResult:
    def __init__(self, points: list[_Hit]) -> None:
        self.points = points


class FakeAsyncQdrant:
    """Tiny in-memory stand-in. Applies the user_id payload filter that the
    real MemoryService passes via ``query_filter``, so behavioural tests are
    realistic without needing a Qdrant container."""

    def __init__(self) -> None:
        self._points: list[dict[str, Any]] = []
        self.last_filter: Filter | None = None
        self.collection_exists = True  # short-circuit ensure_collection

    async def get_collections(self):  # type: ignore[no-untyped-def]
        class _C:
            def __init__(self, name: str) -> None:
                self.name = name

        class _Result:
            def __init__(self, names: list[str]) -> None:
                self.collections = [_C(n) for n in names]

        return _Result(["session_memories"]) if self.collection_exists else _Result([])

    async def create_collection(self, **kwargs: Any) -> None:  # pragma: no cover
        pass

    async def upsert(self, collection_name: str, points: list[Any]) -> None:
        for p in points:
            self._points.append(dict(p.payload))

    async def query_points(  # type: ignore[no-untyped-def]
        self,
        collection_name: str,
        query: list[float],
        query_filter: Filter | None = None,
        limit: int = 3,
        with_payload: bool = True,
    ):
        self.last_filter = query_filter

        matches = list(self._points)
        if query_filter is not None:
            for cond in query_filter.must or []:
                if isinstance(cond, FieldCondition):
                    key = cond.key
                    value = cond.match.value  # type: ignore[union-attr]
                    matches = [m for m in matches if m.get(key) == value]
        return _QueryResult([_Hit(m) for m in matches[:limit]])


# ── Fixtures ──────────────────────────────────────────────────────────────────


@pytest.fixture
def memory_with_fake_qdrant():
    """A MemoryService wired to FakeAsyncQdrant + a deterministic embedder.

    ``ensure_collection`` is short-circuited; ``embed_text`` is patched to
    return a fixed vector so two distinct memories share the same
    similarity score and the user_id filter is the ONLY discriminator.
    """
    svc = MemoryService.__new__(MemoryService)  # type: ignore[call-arg]
    svc._enabled = True
    svc._embed_model = "fake"
    svc._embed_dimensions = 4
    svc._bedrock = None
    svc._qdrant = FakeAsyncQdrant()

    async def _fake_embed(text: str) -> list[float]:
        return [0.1, 0.2, 0.3, 0.4]

    svc.embed_text = _fake_embed  # type: ignore[assignment]
    return svc


# ── Tests ─────────────────────────────────────────────────────────────────────


@pytest.mark.asyncio
async def test_retrieve_applies_user_id_filter(memory_with_fake_qdrant) -> None:
    """The query_filter passed to Qdrant must be a ``FieldCondition`` on the
    ``user_id`` payload key matching the requested user."""
    svc = memory_with_fake_qdrant
    await svc.retrieve_relevant_memories(user_id="usr_A", query="hello", top_k=3)
    flt: Filter = svc._qdrant.last_filter  # type: ignore[attr-defined]

    assert flt is not None
    assert flt.must is not None and len(flt.must) == 1
    cond = flt.must[0]
    assert isinstance(cond, FieldCondition)
    assert cond.key == "user_id"
    assert isinstance(cond.match, MatchValue)
    assert cond.match.value == "usr_A"


@pytest.mark.asyncio
async def test_retrieve_returns_only_requesting_user_memories(memory_with_fake_qdrant) -> None:
    svc = memory_with_fake_qdrant
    await svc.store_session_memory("usr_A", "s1", "User A walked through Sultanahmet")
    await svc.store_session_memory("usr_B", "s2", "User B explored Kadıköy")

    a_memories = await svc.retrieve_relevant_memories("usr_A", "where did I walk", top_k=5)
    assert a_memories == ["User A walked through Sultanahmet"]

    b_memories = await svc.retrieve_relevant_memories("usr_B", "where did I walk", top_k=5)
    assert b_memories == ["User B explored Kadıköy"]


@pytest.mark.asyncio
async def test_retrieve_returns_empty_for_unknown_user(memory_with_fake_qdrant) -> None:
    svc = memory_with_fake_qdrant
    await svc.store_session_memory("usr_A", "s1", "private memory")

    nothing = await svc.retrieve_relevant_memories("usr_unknown", "anything", top_k=5)
    assert nothing == []


@pytest.mark.asyncio
async def test_retrieve_filter_prevents_cross_user_leak_even_with_identical_vectors(
    memory_with_fake_qdrant,
) -> None:
    """A and B's memories share the same embedding — the only thing
    separating them at retrieve time is the payload filter. If the filter
    were ever dropped, A would get B's memory back. This test fails loudly
    on that regression."""
    svc = memory_with_fake_qdrant
    await svc.store_session_memory("usr_A", "s1", "A-only memory")
    await svc.store_session_memory("usr_B", "s2", "B-only memory")
    await svc.store_session_memory("usr_B", "s3", "another B memory")

    result = await svc.retrieve_relevant_memories("usr_A", "anything", top_k=10)
    assert "A-only memory" in result
    assert all("B-only" not in r and "another B" not in r for r in result)


@pytest.mark.asyncio
async def test_store_persists_user_id_in_payload(memory_with_fake_qdrant) -> None:
    """The payload written to Qdrant must carry the user_id — without it
    the retrieve filter has nothing to match on."""
    svc = memory_with_fake_qdrant
    await svc.store_session_memory("usr_A", "s1", "A's memory")

    payloads = svc._qdrant._points  # type: ignore[attr-defined]
    assert len(payloads) == 1
    assert payloads[0]["user_id"] == "usr_A"
    assert payloads[0]["summary"] == "A's memory"


@pytest.mark.asyncio
async def test_disabled_service_returns_empty_and_writes_nothing() -> None:
    """When MEMORY_ENABLED=false (default in unit tests), both store and
    retrieve must be no-ops — no Qdrant calls at all."""
    svc = MemoryService(
        qdrant_url="http://unused",
        aws_region="us-east-1",
        embed_model="fake",
        embed_dimensions=4,
        enabled=False,
    )
    # No exception, returns []
    assert await svc.retrieve_relevant_memories("usr_A", "anything") == []
    # No exception, no-op
    await svc.store_session_memory("usr_A", "s1", "anything")
