import asyncio
import json
import uuid
from datetime import datetime, timezone
from typing import Any

import boto3
from qdrant_client import AsyncQdrantClient
from qdrant_client.models import (
    Distance,
    FieldCondition,
    Filter,
    MatchValue,
    PointStruct,
    VectorParams,
)

from app.utils import logging as log

_COLLECTION = "session_memories"


class MemoryService:
    def __init__(
        self,
        qdrant_url: str,
        aws_region: str,
        embed_model: str,
        embed_dimensions: int,
        enabled: bool = False,
        qdrant_api_key: str = "",
    ) -> None:
        self._enabled = enabled
        self._embed_model = embed_model
        self._embed_dimensions = embed_dimensions
        self._bedrock: Any = None
        self._qdrant: AsyncQdrantClient | None = None
        if enabled:
            self._bedrock = boto3.client("bedrock-runtime", region_name=aws_region)
            self._qdrant = AsyncQdrantClient(
                url=qdrant_url,
                api_key=qdrant_api_key or None,
            )

    async def ensure_collection(self) -> None:
        if not self._enabled or self._qdrant is None:
            return
        try:
            collections = await self._qdrant.get_collections()
            names = {c.name for c in collections.collections}
            if _COLLECTION not in names:
                await self._qdrant.create_collection(
                    collection_name=_COLLECTION,
                    vectors_config=VectorParams(
                        size=self._embed_dimensions, distance=Distance.COSINE
                    ),
                )
                log.API.info(f"[MEMORY] Created Qdrant collection '{_COLLECTION}'")
        except Exception as exc:
            log.API.warning(f"[MEMORY] ensure_collection failed: {exc}")

    async def embed_text(self, text: str) -> list[float]:
        assert self._bedrock is not None
        body = json.dumps({
            "inputText": text,
            "dimensions": self._embed_dimensions,
            "normalize": True,
        })
        response = await asyncio.to_thread(
            self._bedrock.invoke_model,
            modelId=self._embed_model,
            body=body,
            contentType="application/json",
            accept="application/json",
        )
        payload = json.loads(response["body"].read())
        return list(payload["embedding"])

    async def store_session_memory(self, user_id: str, session_id: str, summary: str) -> None:
        if not self._enabled or self._qdrant is None:
            return
        try:
            vector = await self.embed_text(summary)
            point = PointStruct(
                id=str(uuid.uuid4()),
                vector=vector,
                payload={
                    "user_id": user_id,
                    "session_id": session_id,
                    "summary": summary,
                    "timestamp": datetime.now(timezone.utc).isoformat(),
                },
            )
            await self._qdrant.upsert(collection_name=_COLLECTION, points=[point])
            log.API.info(f"[MEMORY] Stored memory user={user_id} session={session_id}")
        except Exception as exc:
            log.API.warning(f"[MEMORY] store_session_memory failed: {exc}")

    async def retrieve_relevant_memories(
        self, user_id: str, query: str, top_k: int = 3
    ) -> list[str]:
        if not self._enabled or self._qdrant is None:
            return []
        try:
            query_vector = await self.embed_text(query)
            results = await self._qdrant.query_points(
                collection_name=_COLLECTION,
                query=query_vector,
                query_filter=Filter(
                    must=[FieldCondition(key="user_id", match=MatchValue(value=user_id))]
                ),
                limit=top_k,
                with_payload=True,
            )
            return [
                hit.payload["summary"]
                for hit in results.points
                if hit.payload and "summary" in hit.payload
            ]
        except Exception as exc:
            log.API.warning(f"[MEMORY] retrieve_relevant_memories failed: {exc}")
            return []
