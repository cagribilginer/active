import json

import redis.asyncio as aioredis

from app.utils import logging as log


class RedisClient:
    def __init__(self, redis_url: str) -> None:
        self._url = redis_url
        self._client: aioredis.Redis | None = None

    async def connect(self) -> None:
        self._client = aioredis.from_url(self._url, decode_responses=True)

    async def close(self) -> None:
        if self._client:
            await self._client.aclose()
            self._client = None

    async def get_cached(self, key: str) -> dict | None:
        if not self._client:
            return None
        raw = await self._client.get(key)
        if raw is None:
            log.CACHE.info(f"MISS {key}")
            return None
        log.CACHE.info(f"HIT {key}")
        return json.loads(raw)

    async def set_cached(self, key: str, value: dict, ttl_seconds: int = 86400) -> None:
        if not self._client:
            return
        await self._client.set(key, json.dumps(value), ex=ttl_seconds)
        log.CACHE.info(f"SET {key} ttl={ttl_seconds}s")

    async def delete_cached(self, key: str) -> None:
        if not self._client:
            return
        await self._client.delete(key)
