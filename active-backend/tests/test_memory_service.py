"""
Tests for MemoryService — all Qdrant and Bedrock (Titan) calls mocked.
MEMORY_ENABLED=false path is the default; enabled path uses patch.
"""
import io
import json
from unittest.mock import AsyncMock, MagicMock, patch

import pytest

from app.services.memory_service import MemoryService

_FAKE_VECTOR = [0.1] * 512


def _patch_bedrock() -> MagicMock:
    """Return a mock boto3.client factory with invoke_model pre-wired to return a Titan-like body."""
    body_payload = json.dumps({"embedding": _FAKE_VECTOR, "inputTextTokenCount": 7})
    mock_stream = MagicMock()
    mock_stream.read.return_value = body_payload.encode("utf-8")

    mock_bedrock = MagicMock()
    mock_bedrock.invoke_model.return_value = {"body": mock_stream}

    mock_cls = MagicMock(return_value=mock_bedrock)
    return mock_cls


# ── Disabled-path tests (no mocking needed) ───────────────────────────────────

@pytest.fixture
def disabled_service() -> MemoryService:
    return MemoryService(
        qdrant_url="http://localhost:6333",
        aws_region="us-east-1",
        embed_model="amazon.titan-embed-text-v2:0",
        embed_dimensions=512,
        enabled=False,
    )


@pytest.mark.asyncio
async def test_disabled_retrieve_returns_empty(disabled_service: MemoryService) -> None:
    result = await disabled_service.retrieve_relevant_memories("u1", "any query")
    assert result == []


@pytest.mark.asyncio
async def test_disabled_store_returns_without_error(disabled_service: MemoryService) -> None:
    await disabled_service.store_session_memory("u1", "s1", "some summary")


@pytest.mark.asyncio
async def test_disabled_ensure_collection_no_op(disabled_service: MemoryService) -> None:
    await disabled_service.ensure_collection()


# ── Enabled-path tests ────────────────────────────────────────────────────────

def _make_enabled_service() -> MemoryService:
    return MemoryService(
        qdrant_url="http://localhost:6333",
        aws_region="us-east-1",
        embed_model="amazon.titan-embed-text-v2:0",
        embed_dimensions=512,
        enabled=True,
    )


@pytest.mark.asyncio
async def test_retrieve_returns_summaries_when_enabled() -> None:
    with (
        patch("app.services.memory_service.AsyncQdrantClient") as mock_qdrant_cls,
        patch("app.services.memory_service.boto3.client", _patch_bedrock()),
    ):
        mock_qdrant = AsyncMock()
        hit = MagicMock()
        hit.payload = {"summary": "User visited Hagia Sophia in the afternoon"}
        query_result = MagicMock()
        query_result.points = [hit]
        mock_qdrant.query_points.return_value = query_result
        mock_qdrant_cls.return_value = mock_qdrant

        service = _make_enabled_service()
        result = await service.retrieve_relevant_memories("u1", "what did I visit?")

        assert result == ["User visited Hagia Sophia in the afternoon"]
        mock_qdrant.query_points.assert_called_once()


@pytest.mark.asyncio
async def test_store_calls_upsert_when_enabled() -> None:
    with (
        patch("app.services.memory_service.AsyncQdrantClient") as mock_qdrant_cls,
        patch("app.services.memory_service.boto3.client", _patch_bedrock()),
    ):
        mock_qdrant = AsyncMock()
        mock_qdrant_cls.return_value = mock_qdrant

        service = _make_enabled_service()
        await service.store_session_memory("u1", "sess1", "User liked the Blue Mosque")

        mock_qdrant.upsert.assert_called_once()
        call_kwargs = mock_qdrant.upsert.call_args.kwargs
        assert call_kwargs["collection_name"] == "session_memories"
        points = call_kwargs["points"]
        assert len(points) == 1
        assert points[0].payload["user_id"] == "u1"
        assert points[0].payload["summary"] == "User liked the Blue Mosque"
        assert len(points[0].vector) == 512


@pytest.mark.asyncio
async def test_ensure_collection_creates_when_missing() -> None:
    with (
        patch("app.services.memory_service.AsyncQdrantClient") as mock_qdrant_cls,
        patch("app.services.memory_service.boto3.client", _patch_bedrock()),
    ):
        mock_qdrant = AsyncMock()
        collections_resp = MagicMock()
        collections_resp.collections = []
        mock_qdrant.get_collections.return_value = collections_resp
        mock_qdrant_cls.return_value = mock_qdrant

        service = _make_enabled_service()
        await service.ensure_collection()

        mock_qdrant.create_collection.assert_called_once()
        call_kwargs = mock_qdrant.create_collection.call_args.kwargs
        assert call_kwargs["vectors_config"].size == 512


@pytest.mark.asyncio
async def test_ensure_collection_skips_when_already_exists() -> None:
    with (
        patch("app.services.memory_service.AsyncQdrantClient") as mock_qdrant_cls,
        patch("app.services.memory_service.boto3.client", _patch_bedrock()),
    ):
        mock_qdrant = AsyncMock()
        existing = MagicMock()
        existing.name = "session_memories"
        collections_resp = MagicMock()
        collections_resp.collections = [existing]
        mock_qdrant.get_collections.return_value = collections_resp
        mock_qdrant_cls.return_value = mock_qdrant

        service = _make_enabled_service()
        await service.ensure_collection()

        mock_qdrant.create_collection.assert_not_called()


@pytest.mark.asyncio
async def test_retrieve_returns_empty_on_exception() -> None:
    with (
        patch("app.services.memory_service.AsyncQdrantClient") as mock_qdrant_cls,
        patch("app.services.memory_service.boto3.client", _patch_bedrock()),
    ):
        mock_qdrant = AsyncMock()
        mock_qdrant.query_points.side_effect = ConnectionError("qdrant unavailable")
        mock_qdrant_cls.return_value = mock_qdrant

        service = _make_enabled_service()
        result = await service.retrieve_relevant_memories("u1", "query")

        assert result == []
