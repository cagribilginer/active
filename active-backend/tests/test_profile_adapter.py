"""
Unit tests for the Flutter ⇄ backend profile shape adapter.

Pure functions, no I/O. Pins the contract between Flutter's nested
``UserProfile`` JSON (stored in ``profiles.profile_data``) and the
backend's flat ``UserProfileRow``.
"""

from app.services.profile_adapter import (
    _denormalize_pace,
    _normalize_pace,
    deep_merge,
    profile_data_to_row,
    row_patch_to_json_patch,
)


# ── _normalize_pace / _denormalize_pace ──────────────────────────────────────


def test_normalize_pace_slow() -> None:
    assert _normalize_pace("Slow") == "slow"


def test_normalize_pace_balanced_maps_to_moderate() -> None:
    assert _normalize_pace("Balanced") == "moderate"


def test_normalize_pace_fast() -> None:
    assert _normalize_pace("Fast") == "fast"


def test_normalize_pace_case_insensitive() -> None:
    assert _normalize_pace("BALANCED") == "moderate"
    assert _normalize_pace("slow") == "slow"


def test_normalize_pace_unknown_defaults_to_moderate() -> None:
    assert _normalize_pace("turbo") == "moderate"


def test_normalize_pace_none_defaults_to_moderate() -> None:
    assert _normalize_pace(None) == "moderate"


def test_normalize_pace_non_string_defaults_to_moderate() -> None:
    assert _normalize_pace(42) == "moderate"


def test_denormalize_pace_round_trip() -> None:
    assert _denormalize_pace(_normalize_pace("Slow")) == "Slow"
    assert _denormalize_pace(_normalize_pace("Balanced")) == "Balanced"
    assert _denormalize_pace(_normalize_pace("Fast")) == "Fast"


def test_denormalize_pace_unknown_defaults_to_balanced() -> None:
    assert _denormalize_pace("dawdle") == "Balanced"


# ── profile_data_to_row — happy path ──────────────────────────────────────────


def _full_flutter_profile() -> dict:
    return {
        "basic": {"name": "Mert", "age": 28},
        "travelPersona": {
            "interests": [
                {"label": "history", "icon": "🏛️"},
                {"label": "architecture"},
            ],
            "pace": "Balanced",
        },
        "preferences": {
            "avoidances": ["crowded_places"],
            "healthConditions": ["knee_injury"],
            "dietPreferences": ["vegetarian"],
            "safetyRouting": True,
            "voice": "Kore",
            "language": "tr",
        },
        "behavior": {
            "likes": ["coffee", "rooftops"],
            "dislikes": ["loud_music"],
        },
        "visited_place_ids": ["ChIJabc"],
        "visited_place_names": {"ChIJabc": "Hagia Sophia"},
        "updatedAt": "2026-05-12T14:00:00Z",
    }


def test_profile_data_to_row_happy_path() -> None:
    row = profile_data_to_row(_full_flutter_profile(), "usr_mert_42")

    assert row.user_id == "usr_mert_42"
    assert row.display_name == "Mert"
    assert row.preferred_language == "tr"
    assert row.interests == ["history", "architecture"]
    assert row.avoidances == ["crowded_places"]
    assert row.pace_preference == "moderate"  # Balanced → moderate
    assert row.health_conditions == ["knee_injury"]
    assert row.dietary_needs == ["vegetarian"]
    assert row.likes == ["coffee", "rooftops"]
    assert row.dislikes == ["loud_music"]
    assert row.safety_routing is True
    assert row.voice == "Kore"
    assert row.visited_place_ids == ["ChIJabc"]
    assert row.visited_place_names == {"ChIJabc": "Hagia Sophia"}
    assert row.updated_at == "2026-05-12T14:00:00Z"


# ── profile_data_to_row — defensive cases ────────────────────────────────────


def test_profile_data_to_row_empty_dict() -> None:
    row = profile_data_to_row({}, "usr_empty")
    assert row.user_id == "usr_empty"
    assert row.display_name is None
    assert row.preferred_language == "en"
    assert row.interests == []
    assert row.avoidances == []
    assert row.pace_preference == "moderate"
    assert row.health_conditions == []
    assert row.dietary_needs == []
    assert row.likes == []
    assert row.dislikes == []
    assert row.safety_routing is True
    assert row.voice is None
    assert row.visited_place_ids == []


def test_profile_data_to_row_none() -> None:
    row = profile_data_to_row(None, "usr_none")
    assert row.user_id == "usr_none"
    assert row.interests == []
    assert row.pace_preference == "moderate"


def test_profile_data_to_row_null_nested_objects() -> None:
    raw = {"basic": None, "travelPersona": None, "preferences": None, "behavior": None}
    row = profile_data_to_row(raw, "usr_nulls")
    assert row.interests == []
    assert row.avoidances == []
    assert row.dietary_needs == []
    assert row.likes == []


def test_profile_data_to_row_string_interests_also_accepted() -> None:
    # Defensive: future Flutter versions might store plain strings.
    raw = {"travelPersona": {"interests": ["history", "art"]}}
    row = profile_data_to_row(raw, "usr_x")
    assert row.interests == ["history", "art"]


def test_profile_data_to_row_skips_malformed_interest_items() -> None:
    raw = {
        "travelPersona": {
            "interests": [
                {"label": "history"},
                {"icon": "🎨"},  # missing label — dropped
                None,            # not a dict or str — dropped
                "architecture",  # plain string — kept
                {"label": ""},   # empty label — dropped
            ]
        }
    }
    row = profile_data_to_row(raw, "usr_y")
    assert row.interests == ["history", "architecture"]


# ── row_patch_to_json_patch ──────────────────────────────────────────────────


def test_row_patch_to_json_patch_interests_become_label_objects() -> None:
    patch = row_patch_to_json_patch({"interests": ["history", "art"]})
    assert patch == {"travelPersona": {"interests": [{"label": "history"}, {"label": "art"}]}}


def test_row_patch_to_json_patch_pace_denormalises() -> None:
    patch = row_patch_to_json_patch({"pace_preference": "fast"})
    assert patch == {"travelPersona": {"pace": "Fast"}}


def test_row_patch_to_json_patch_phase_c_fields_land_under_preferences() -> None:
    patch = row_patch_to_json_patch({
        "avoidances": ["loud"],
        "health_conditions": ["asthma"],
        "dietary_needs": ["vegan"],
        "safety_routing": False,
        "voice": "Kore",
    })
    assert patch["preferences"]["avoidances"] == ["loud"]
    assert patch["preferences"]["healthConditions"] == ["asthma"]
    assert patch["preferences"]["dietPreferences"] == ["vegan"]
    assert patch["preferences"]["safetyRouting"] is False
    assert patch["preferences"]["voice"] == "Kore"


def test_row_patch_to_json_patch_behavior_likes_dislikes() -> None:
    patch = row_patch_to_json_patch({"likes": ["coffee"], "dislikes": ["loud"]})
    assert patch == {"behavior": {"likes": ["coffee"], "dislikes": ["loud"]}}


def test_row_patch_to_json_patch_visited_places_top_level() -> None:
    patch = row_patch_to_json_patch({
        "visited_place_ids": ["ChIJabc"],
        "visited_place_names": {"ChIJabc": "Hagia Sophia"},
    })
    assert patch == {
        "visited_place_ids": ["ChIJabc"],
        "visited_place_names": {"ChIJabc": "Hagia Sophia"},
    }


def test_row_patch_to_json_patch_empty_patch() -> None:
    assert row_patch_to_json_patch({}) == {}


# ── Round-trip ───────────────────────────────────────────────────────────────


def test_round_trip_preserves_known_fields() -> None:
    original = _full_flutter_profile()
    row = profile_data_to_row(original, "usr_round_trip")

    # Build a patch from all flat backend fields the adapter knows about.
    patch = row_patch_to_json_patch({
        "interests": row.interests,
        "avoidances": row.avoidances,
        "pace_preference": row.pace_preference,
        "health_conditions": row.health_conditions,
        "dietary_needs": row.dietary_needs,
        "safety_routing": row.safety_routing,
        "voice": row.voice,
        "preferred_language": row.preferred_language,
        "likes": row.likes,
        "dislikes": row.dislikes,
        "visited_place_ids": row.visited_place_ids,
        "visited_place_names": row.visited_place_names,
        "display_name": row.display_name,
    })

    merged = deep_merge(original, patch)
    # Flutter-only fields (basic.age, the 'icon' field on interests) must survive.
    assert merged["basic"]["age"] == 28
    # The known fields equal what we wrote.
    assert merged["preferences"]["safetyRouting"] is True
    assert merged["travelPersona"]["pace"] == "Balanced"
    # Re-parsing the merged blob gives the same backend row.
    row2 = profile_data_to_row(merged, "usr_round_trip")
    assert row2.interests == row.interests
    assert row2.avoidances == row.avoidances
    assert row2.health_conditions == row.health_conditions


# ── deep_merge ───────────────────────────────────────────────────────────────


def test_deep_merge_scalar_overwrites() -> None:
    assert deep_merge({"a": 1}, {"a": 2}) == {"a": 2}


def test_deep_merge_recursive_dict_merge() -> None:
    base = {"a": {"x": 1, "y": 2}}
    patch = {"a": {"y": 20, "z": 3}}
    assert deep_merge(base, patch) == {"a": {"x": 1, "y": 20, "z": 3}}


def test_deep_merge_list_overwrites_not_concats() -> None:
    # Lists must be replaced, not concatenated — the caller is responsible
    # for merging at the field level (we don't know if order matters).
    base = {"interests": ["a", "b"]}
    patch = {"interests": ["c"]}
    assert deep_merge(base, patch) == {"interests": ["c"]}


def test_deep_merge_preserves_flutter_only_keys() -> None:
    base = {"basic": {"name": "Mert", "age": 28}, "profileImageUrl": "https://..."}
    patch = {"basic": {"name": "Mert C."}}
    merged = deep_merge(base, patch)
    assert merged["basic"]["name"] == "Mert C."
    assert merged["basic"]["age"] == 28
    assert merged["profileImageUrl"] == "https://..."
