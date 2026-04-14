import asyncio
from functools import partial

from supabase import Client, create_client

from app.models.db_models import ChatHistoryRow, UserProfileRow
from app.utils import logging as log


class SupabaseClient:
    def __init__(self, url: str, service_key: str) -> None:
        self._client: Client = create_client(url, service_key)

    async def insert_chat_turn(self, row: ChatHistoryRow) -> None:
        data = row.model_dump(exclude_none=True)
        fn = partial(self._client.table("chat_history").insert(data).execute)
        await asyncio.get_event_loop().run_in_executor(None, fn)
        log.DB.info(f"Persisted turn for session {row.session_id}")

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

    async def get_user_profile(self, user_id: str) -> UserProfileRow | None:
        fn = partial(
            self._client.table("user_profiles")
            .select("*")
            .eq("user_id", user_id)
            .maybe_single()
            .execute
        )
        result = await asyncio.get_event_loop().run_in_executor(None, fn)
        if not result or not result.data:
            return None
        return UserProfileRow.model_validate(result.data)

    async def upsert_user_profile(self, profile: UserProfileRow) -> None:
        data = profile.model_dump(exclude_none=True)
        fn = partial(
            self._client.table("user_profiles")
            .upsert(data, on_conflict="user_id")
            .execute
        )
        await asyncio.get_event_loop().run_in_executor(None, fn)
        log.DB.info(f"Upserted profile for {profile.user_id}")
