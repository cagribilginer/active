from app.models.db_models import UserProfileRow
from app.services.redis_client import RedisClient
from app.services.supabase_client import SupabaseClient
from app.tools.base import Tool
from app.utils import logging as log

_DEFAULT_PROFILE = {
    "interests": [],
    "avoidances": [],
    "pace_preference": "moderate",
    "health_conditions": [],
    "dietary_needs": [],
    "likes": [],
    "dislikes": [],
    "visited_place_ids": [],
    "is_new_user": True,
}


class UserProfileTool(Tool):
    """Read the user's profile from ``profiles.profile_data`` (cached in Redis)."""

    def __init__(
        self,
        supabase_client: SupabaseClient,
        redis: RedisClient | None = None,
    ) -> None:
        self._supabase = supabase_client
        self._redis = redis

    @property
    def name(self) -> str:
        return "get_user_profile"

    @property
    def description(self) -> str:
        return (
            "Read the user's profile including their interests, avoidances, pace preference, "
            "health conditions, dietary needs, likes/dislikes, and previously visited places. "
            "Use this to personalize recommendations and avoid suggesting things the user dislikes."
        )

    @property
    def parameters(self) -> dict:
        return {
            "type": "object",
            "properties": {
                "user_id": {
                    "type": "string",
                    "description": "The unique identifier of the user.",
                }
            },
            "required": ["user_id"],
        }

    async def execute(self, args: dict) -> dict:
        user_id: str = args.get("user_id", "")
        try:
            if self._redis is not None:
                profile = await self._supabase.get_user_profile_cached(user_id, self._redis)
            else:
                profile = await self._supabase.get_user_profile(user_id)
        except Exception as exc:
            log.TOOLS.warning(f"get_user_profile → Supabase unavailable for {user_id}: {exc}")
            return {**_DEFAULT_PROFILE, "profile_source": "default_fallback"}

        if profile is None:
            log.TOOLS.info(f"get_user_profile → no profile found for {user_id}, returning defaults")
            return dict(_DEFAULT_PROFILE)

        log.TOOLS.info(f"get_user_profile → found profile for {user_id}")
        return {
            "interests": profile.interests,
            "avoidances": profile.avoidances,
            "pace_preference": profile.pace_preference,
            "health_conditions": profile.health_conditions,
            "dietary_needs": profile.dietary_needs,
            "likes": profile.likes,
            "dislikes": profile.dislikes,
            "visited_place_ids": profile.visited_place_ids,
            "is_new_user": False,
        }


class UpdateUserProfileTool(Tool):
    """LLM-driven profile updates. Writes to ``profiles.profile_data`` via JSON merge."""

    def __init__(
        self,
        supabase_client: SupabaseClient,
        redis: RedisClient | None = None,
    ) -> None:
        self._supabase = supabase_client
        self._redis = redis

    @property
    def name(self) -> str:
        return "update_user_profile"

    @property
    def description(self) -> str:
        return (
            "Update the user's profile with new inferred preferences. Use this when you learn "
            "something new about the user's preferences from the conversation — for example, if "
            "they express interest in street food or dislike for crowded places."
        )

    @property
    def parameters(self) -> dict:
        return {
            "type": "object",
            "properties": {
                "user_id": {
                    "type": "string",
                    "description": "The unique identifier of the user.",
                },
                "add_interests": {
                    "type": "array",
                    "items": {"type": "string"},
                    "description": "New interests to add to the profile.",
                },
                "add_avoidances": {
                    "type": "array",
                    "items": {"type": "string"},
                    "description": "New avoidances to add to the profile.",
                },
                "add_visited_place_ids": {
                    "type": "array",
                    "items": {"type": "string"},
                    "description": "Place IDs to add to the visited list.",
                },
                "pace_preference": {
                    "type": "string",
                    "description": "Updated pace preference: slow, moderate, or fast.",
                },
            },
            "required": ["user_id"],
        }

    async def execute(self, args: dict) -> dict:
        user_id: str = args.get("user_id", "")

        try:
            current = await self._supabase.get_user_profile(user_id)
        except Exception as exc:
            log.TOOLS.warning(f"update_user_profile → Supabase unavailable for {user_id}: {exc}")
            return {**_DEFAULT_PROFILE, "profile_source": "default_fallback"}

        if current is None:
            current = UserProfileRow(user_id=user_id)

        new_interests: list[str] = args.get("add_interests") or []
        new_avoidances: list[str] = args.get("add_avoidances") or []
        new_visited: list[str] = args.get("add_visited_place_ids") or []
        new_pace: str | None = args.get("pace_preference")

        merged_interests = _merge_unique(current.interests, new_interests)
        merged_avoidances = _merge_unique(current.avoidances, new_avoidances)
        merged_visited = _merge_unique(current.visited_place_ids, new_visited)

        patch: dict = {}
        if new_interests:
            patch["interests"] = merged_interests
        if new_avoidances:
            patch["avoidances"] = merged_avoidances
        if new_visited:
            patch["visited_place_ids"] = merged_visited
        if new_pace:
            patch["pace_preference"] = new_pace

        if patch:
            try:
                await self._supabase.upsert_user_profile(user_id, patch, redis=self._redis)
            except Exception as exc:
                log.TOOLS.warning(f"update_user_profile → Supabase upsert failed for {user_id}: {exc}")
                return {**_DEFAULT_PROFILE, "profile_source": "default_fallback"}

            log.TOOLS.info(f"update_user_profile → upserted profile for {user_id}")

        return {
            "interests": merged_interests,
            "avoidances": merged_avoidances,
            "pace_preference": new_pace if new_pace else current.pace_preference,
            "visited_place_ids": merged_visited,
            "is_new_user": False,
        }


def _merge_unique(existing: list[str], additions: list[str]) -> list[str]:
    seen: set[str] = set(existing)
    result = list(existing)
    for item in additions:
        if item not in seen:
            seen.add(item)
            result.append(item)
    return result
