"""
Post-response background tasks: DB persistence, profile updates, place pre-caching.

These functions are scheduled as FastAPI BackgroundTasks after the response has
been returned to the client, so they must never block the response path.
"""
import re

from app.models.agent_response import AgentResponse
from app.models.context_packet import ContextPacket
from app.models.db_models import ChatHistoryRow
from app.services.supabase_client import SupabaseClient
from app.tools.places import PlacesTool
from app.utils import logging as log

# Regex that matches Google Place ID patterns (ChIJ… format, 27+ chars)
_PLACE_ID_RE = re.compile(r"\bChIJ[A-Za-z0-9_-]{10,}\b")


async def persist_conversation_turn(
    supabase: SupabaseClient,
    packet: ContextPacket,
    response: AgentResponse,
) -> None:
    """Insert the user message and assistant reply into chat_history."""
    context_snapshot: dict = {
        "user_id": packet.user_id,
        "session_id": packet.session_id,
        "modality": packet.input.modality,
        "latitude": packet.location.latitude,
        "longitude": packet.location.longitude,
        "time_of_day": packet.physical.time_of_day,
        "step_count": packet.physical.step_count,
    }

    user_row = ChatHistoryRow(
        user_id=packet.user_id,
        session_id=packet.session_id,
        role="user",
        content=packet.input.text,
        mode=response.mode,
        context_snapshot=context_snapshot,
    )

    assistant_row = ChatHistoryRow(
        user_id=packet.user_id,
        session_id=packet.session_id,
        role="assistant",
        content=response.reply_text,
        mode=response.mode,
        context_snapshot=context_snapshot,
    )

    try:
        await supabase.insert_chat_turn(user_row)
        await supabase.insert_chat_turn(assistant_row)
        log.DB.info(f"Persisted turn for session {packet.session_id}")
    except Exception as exc:
        log.DB.warning(f"Failed to persist conversation turn: {exc}")


async def update_profile_from_conversation(
    supabase: SupabaseClient,
    user_id: str,
    tool_results: list[dict],
) -> None:
    """
    Add any Places lookups from this request to the user's visited_place_ids.

    If the UpdateUserProfileTool was already called during this request, the
    profile was updated by the tool — skip to avoid a double-write.
    """
    profile_already_updated = any(
        entry.get("tool") == "update_user_profile" for entry in tool_results
    )

    if profile_already_updated:
        log.DB.info(f"Profile already updated by tool for {user_id} — skipping side-effect")
        return

    visited_entries: list[tuple[str, str]] = [
        (entry["args"]["place_id"], entry.get("result", {}).get("name", ""))
        for entry in tool_results
        if entry.get("tool") == "get_place_details"
        and "error" not in entry.get("result", {})
        and entry.get("args", {}).get("place_id")
    ]

    if not visited_entries:
        return

    try:
        existing = await supabase.get_user_profile(user_id)
        existing_ids = existing.visited_place_ids if existing is not None else []
        existing_names = existing.visited_place_names if existing is not None else {}

        new_ids = [pid for pid, _ in visited_entries]
        merged_ids = list(dict.fromkeys(existing_ids + new_ids))
        merged_names = {**existing_names, **{pid: name for pid, name in visited_entries if name}}

        await supabase.upsert_user_profile(
            user_id,
            {"visited_place_ids": merged_ids, "visited_place_names": merged_names},
        )
        log.DB.info(f"Updated profile for {user_id} (+{len(visited_entries)} places)")
    except Exception as exc:
        log.DB.warning(f"Failed to update profile for {user_id}: {exc}")


async def precache_mentioned_places(
    places_tool: PlacesTool,
    response_text: str,
) -> None:
    """
    Find any Google Place IDs mentioned in the response and ensure they are
    cached, so the next AR tap on those places is instant.

    Best-effort — errors are logged as warnings, never raised.
    """
    found_ids = _PLACE_ID_RE.findall(response_text)
    if not found_ids:
        return

    cached_count = 0
    for place_id in dict.fromkeys(found_ids):  # deduplicate, preserve order
        try:
            cached = await places_tool._redis.get_cached(f"place:{place_id}")
            if cached is not None:
                continue
            await places_tool.execute({"place_id": place_id})
            cached_count += 1
        except Exception as exc:
            log.CACHE.warning(f"Pre-cache failed for {place_id}: {exc}")

    log.CACHE.info(f"Pre-cached {cached_count} places")
