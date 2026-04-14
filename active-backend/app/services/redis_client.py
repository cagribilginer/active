import asyncio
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

    async def acquire_lock(self, lock_key: str, ttl_seconds: int = 10) -> bool:
        if not self._client:
            return True
        acquired = await self._client.set(lock_key, "1", ex=ttl_seconds, nx=True)
        if acquired:
            log.CACHE.info(f"LOCK acquired {lock_key} ttl={ttl_seconds}s")
        return bool(acquired)

    async def release_lock(self, lock_key: str) -> None:
        if not self._client:
            return
        await self._client.delete(lock_key)

    async def wait_for_cache(
        self, key: str, max_wait_s: float = 2.0, poll_interval_s: float = 0.1
    ) -> dict | None:
        if not self._client:
            return None
        waited = 0.0
        while waited < max_wait_s:
            await asyncio.sleep(poll_interval_s)
            waited += poll_interval_s
            raw = await self._client.get(key)
            if raw is not None:
                log.CACHE.info(f"HIT-after-wait {key} waited={waited:.1f}s")
                return json.loads(raw)
        return None
