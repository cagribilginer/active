"""Adapter between Flutter's nested ``profiles.profile_data`` JSON shape and
the backend's flat ``UserProfileRow`` Pydantic model.

Phase C source-of-truth: Flutter writes the entire ``UserProfile`` JSON blob
to a single ``profile_data`` JSONB column on the ``profiles`` table. The
backend reads from that column directly (no separate ``user_profiles``
table). This module is the only place that knows the Flutter JSON shape —
everything downstream consumes ``UserProfileRow`` as before.

Pure functions, no I/O.
"""
from __future__ import annotations

from typing import Any

from app.models.db_models import UserProfileRow


# Flutter persists pace as one of three capitalised labels. The backend prompt
# templates expect free-form lowercase ("slow" / "moderate" / "fast"). Map both
# ways so reads + writes round-trip cleanly.
_PACE_FROM_FLUTTER: dict[str, str] = {
    "slow": "slow",
    "balanced": "moderate",
    "fast": "fast",
}
_PACE_TO_FLUTTER: dict[str, str] = {
    "slow": "Slow",
    "moderate": "Balanced",
    "fast": "Fast",
}


def _normalize_pace(raw: Any) -> str:
    """Flutter pace label → backend pace string. Unknown values fall back to ``moderate``."""
    if not isinstance(raw, str):
        return "moderate"
    return _PACE_FROM_FLUTTER.get(raw.strip().lower(), "moderate")


def _denormalize_pace(backend_pace: str) -> str:
    """Backend pace → Flutter capitalised label. Unknown values default to ``Balanced``."""
    return _PACE_TO_FLUTTER.get((backend_pace or "").strip().lower(), "Balanced")


def profile_data_to_row(profile_data: dict | None, user_id: str) -> UserProfileRow:
    """Flatten Flutter's ``UserProfile`` JSON into a backend ``UserProfileRow``.

    Defensive — every nested object is optional; missing keys produce safe
    defaults so a malformed or partially-migrated profile never crashes a
    request.
    """
    data: dict = profile_data or {}
    basic: dict = data.get("basic") or {}
    persona: dict = data.get("travelPersona") or {}
    prefs: dict = data.get("preferences") or {}
    behavior: dict = data.get("behavior") or {}

    raw_interests = persona.get("interests") or []
    interests: list[str] = []
    for item in raw_interests:
        if isinstance(item, dict):
            label = item.get("label")
            if isinstance(label, str) and label:
                interests.append(label)
        elif isinstance(item, str) and item:
            interests.append(item)

    return UserProfileRow(
        user_id=user_id,
        display_name=basic.get("name") or None,
        preferred_language=(prefs.get("language") or "en"),
        interests=interests,
        avoidances=list(prefs.get("avoidances") or []),
        pace_preference=_normalize_pace(persona.get("pace")),
        health_conditions=list(prefs.get("healthConditions") or []),
        dietary_needs=list(prefs.get("dietPreferences") or []),
        likes=list(behavior.get("likes") or []),
        dislikes=list(behavior.get("dislikes") or []),
        safety_routing=bool(prefs.get("safetyRouting", True)),
        voice=(prefs.get("voice") or None),
        visited_place_ids=list(data.get("visited_place_ids") or []),
        visited_place_names=dict(data.get("visited_place_names") or {}),
        updated_at=data.get("updatedAt"),
    )


def row_patch_to_json_patch(patch: dict) -> dict:
    """Convert a flat backend-field patch into a Flutter-shape JSON patch.

    Used by ``upsert_user_profile`` to translate writes from the backend's
    flat dict vocabulary back into the nested ``profile_data`` shape, so a
    JSON deep-merge in Supabase preserves Flutter-only fields the backend
    doesn't know about (e.g. ``basic.name``, ``visitedCountries``).
    """
    result: dict = {}
    persona: dict = {}
    prefs: dict = {}
    behavior: dict = {}

    if "interests" in patch:
        persona["interests"] = [{"label": i} for i in (patch["interests"] or [])]
    if "pace_preference" in patch:
        persona["pace"] = _denormalize_pace(patch["pace_preference"])

    if "avoidances" in patch:
        prefs["avoidances"] = list(patch["avoidances"] or [])
    if "health_conditions" in patch:
        prefs["healthConditions"] = list(patch["health_conditions"] or [])
    if "dietary_needs" in patch:
        prefs["dietPreferences"] = list(patch["dietary_needs"] or [])
    if "safety_routing" in patch:
        prefs["safetyRouting"] = bool(patch["safety_routing"])
    if "voice" in patch:
        prefs["voice"] = patch["voice"]
    if "preferred_language" in patch:
        prefs["language"] = patch["preferred_language"]

    if "likes" in patch:
        behavior["likes"] = list(patch["likes"] or [])
    if "dislikes" in patch:
        behavior["dislikes"] = list(patch["dislikes"] or [])

    if persona:
        result["travelPersona"] = persona
    if prefs:
        result["preferences"] = prefs
    if behavior:
        result["behavior"] = behavior

    if "display_name" in patch:
        result.setdefault("basic", {})["name"] = patch["display_name"]
    if "visited_place_ids" in patch:
        result["visited_place_ids"] = list(patch["visited_place_ids"] or [])
    if "visited_place_names" in patch:
        result["visited_place_names"] = dict(patch["visited_place_names"] or {})

    return result


def deep_merge(base: dict, patch: dict) -> dict:
    """Recursive dict merge — patch wins on scalar / list overlaps."""
    out = dict(base)
    for key, value in patch.items():
        if (
            key in out
            and isinstance(out[key], dict)
            and isinstance(value, dict)
        ):
            out[key] = deep_merge(out[key], value)
        else:
            out[key] = value
    return out
