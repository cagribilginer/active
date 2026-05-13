import asyncio
from functools import partial

from supabase import Client, create_client

from app.models.db_models import ChatHistoryRow, UserProfileRow
from app.services.profile_adapter import (
    deep_merge,
    profile_data_to_row,
    row_patch_to_json_patch,
)
from app.utils import logging as log

_PROFILE_CACHE_PREFIX = "profile:"
_DEFAULT_PROFILE_TTL_SECONDS = 600  # 10 min — Phase C decision.


class SupabaseClient:
    def __init__(self, url: str, service_key: str) -> None:
        self._client: Client = create_client(url, service_key)

    # ── chat_history ──────────────────────────────────────────────────────────

    async def insert_chat_turn(self, row: ChatHistoryRow) -> None:
        data = row.model_dump(exclude_none=True)
        fn = partial(self._client.table("chat_history").insert(data).execute)
        await asyncio.get_event_loop().run_in_executor(None, fn)
        log.DB.info(f"Persisted turn for session {row.session_id}")

    # ── chat_history READ — analytics tooling only ────────────────────────────
    # IMPORTANT: this method must NOT be wired into prompt assembly or any
    # LLM reasoning-context path. Qdrant (MemoryService) is the sole
    # reasoning-memory source per the project memory contract; Supabase
    # chat_history is write-only from the request path (logging /
    # analytics / future migration tooling). See CLAUDE.md "Pipeline
    # contracts" section and tests/test_chat_history_boundary.py.

    async def get_chat_history(self, session_id: str, limit: int = 20) -> list[ChatHistoryRow]:
        fn = partial(
            self._client.table("chat_history")
            .select("*")
            .eq("session_id", session_id)
            .order("created_at", desc=False)
            .limit(limit)
            .execute
        )
        result = await asyncio.get_event_loop().run_in_executor(None, fn)
        return [ChatHistoryRow.model_validate(row) for row in (result.data or [])]

    # ── profiles ──────────────────────────────────────────────────────────────

    async def _fetch_raw_profile_data(self, user_id: str) -> dict | None:
        """Internal: return the raw ``profile_data`` dict or ``None`` if no row.

        Supabase convention: the ``profiles`` table's primary key column is
        ``id`` (a FK to ``auth.users.id``), not ``user_id``. We pass the
        authenticated ``sub`` claim as the lookup value.
        """
        fn = partial(
            self._client.table("profiles")
            .select("profile_data, updated_at")
            .eq("id", user_id)
            .maybe_single()
            .execute
        )
        result = await asyncio.get_event_loop().run_in_executor(None, fn)
        if not result or not result.data:
            return None
        return result.data.get("profile_data") or {}

    async def get_user_profile(self, user_id: str) -> UserProfileRow | None:
        """Read from ``profiles.profile_data`` (Flutter's source-of-truth column)."""
        raw = await self._fetch_raw_profile_data(user_id)
        if raw is None:
            return None
        return profile_data_to_row(raw, user_id)

    async def get_user_profile_cached(
        self,
        user_id: str,
        redis: object,
        ttl_seconds: int = _DEFAULT_PROFILE_TTL_SECONDS,
    ) -> UserProfileRow | None:
        """Cached read. Falls through to Supabase on miss, populates Redis on success."""
        cache_key = f"{_PROFILE_CACHE_PREFIX}{user_id}"
        try:
            cached = await redis.get_cached(cache_key)  # type: ignore[attr-defined]
        except Exception as exc:
            log.CACHE.warning(f"Profile cache lookup failed for {user_id}: {exc}")
            cached = None
        if cached is not None:
            return UserProfileRow.model_validate(cached)

        row = await self.get_user_profile(user_id)
        if row is not None:
            try:
                await redis.set_cached(  # type: ignore[attr-defined]
                    cache_key, row.model_dump(), ttl_seconds=ttl_seconds,
                )
            except Exception as exc:
                log.CACHE.warning(f"Profile cache write failed for {user_id}: {exc}")
        return row

    async def upsert_user_profile(
        self,
        user_id: str,
        patch: dict,
        redis: object | None = None,
    ) -> None:
        """Merge a flat backend-field patch into ``profiles.profile_data``.

        The patch keys are backend field names (``interests``,
        ``visited_place_ids``, ``pace_preference``, etc.); they're translated
        to Flutter's nested JSON shape inside ``row_patch_to_json_patch``.
        Deep-merge preserves Flutter-only fields (``basic.name``,
        ``visitedCountries``, ...) that the backend doesn't model.

        If ``redis`` is provided, the profile cache key is invalidated so the
        next read sees fresh data.
        """
        if not patch:
            return

        json_patch = row_patch_to_json_patch(patch)
        existing = await self._fetch_raw_profile_data(user_id)
        merged = deep_merge(existing or {}, json_patch) if existing else json_patch

        # Supabase's profiles table PK is ``id`` (FK → auth.users.id).
        payload = {"id": user_id, "profile_data": merged}

        fn = partial(
            self._client.table("profiles")
            .upsert(payload, on_conflict="id")
            .execute
        )
        await asyncio.get_event_loop().run_in_executor(None, fn)
        log.DB.info(f"Upserted profile for {user_id} (fields: {sorted(patch.keys())})")

        if redis is not None:
            try:
                await redis.delete_cached(f"{_PROFILE_CACHE_PREFIX}{user_id}")  # type: ignore[attr-defined]
            except Exception as exc:
                log.CACHE.warning(f"Profile cache invalidation failed for {user_id}: {exc}")
