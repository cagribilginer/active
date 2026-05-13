"""
Tests for prompt assembly functions.

Pure logic — no I/O, no mocks. TESTING.md minimum: 3 tests.
We cover informational build, companion build, context dict assembly,
history conversion, and edge cases for missing optional fields.
"""
import json
from pathlib import Path

import pytest

from app.agent.prompts import (
    COMPANION_BLOCK,
    EMOTION_TAG_INSTRUCTION,
    INFORMATIONAL_BLOCK,
    SHARED_PREAMBLE,
    build_context_dict,
    build_conversation_history,
    build_system_prompt,
    extract_recently_mentioned_place_ids,
)
from app.models.context_packet import ContextPacket

PACKETS_DIR = Path(__file__).parent / "dummy_packets"

# ── Shared fixtures ───────────────────────────────────────────────────────────

@pytest.fixture
def hagia_sophia_packet() -> ContextPacket:
    with open(PACKETS_DIR / "istanbul_hagia_sophia.json") as f:
        return ContextPacket.model_validate(json.load(f))


@pytest.fixture
def voice_tired_packet() -> ContextPacket:
    with open(PACKETS_DIR / "istanbul_voice_tired.json") as f:
        return ContextPacket.model_validate(json.load(f))


@pytest.fixture
def hagia_sophia_context_rules() -> dict:
    # 6200 steps = moderate fatigue, 15:32 = afternoon, clear weather
    return {
        "fatigue_level": "moderate",
        "time_period": "afternoon",
        "safety_note": "none",
        "weather_advisory": "comfortable",
        "recommendation_hint": "Moderate fatigue in the afternoon — a short break or snack stop could help",
    }


@pytest.fixture
def voice_tired_context_rules() -> dict:
    # 9400 steps = high fatigue, 16:45 = afternoon
    return {
        "fatigue_level": "high",
        "time_period": "afternoon",
        "safety_note": "none",
        "weather_advisory": "comfortable",
        "recommendation_hint": "User is fatigued — suggest a rest stop, café, or shorter route",
    }


# ── build_context_dict ────────────────────────────────────────────────────────

def test_context_dict_contains_all_required_keys(
    hagia_sophia_packet: ContextPacket,
    hagia_sophia_context_rules: dict,
) -> None:
    ctx = build_context_dict(hagia_sophia_packet, hagia_sophia_context_rules)

    required_keys = [
        "latitude", "longitude", "time_of_day", "weather_condition",
        "temperature_c", "step_count", "fatigue_level", "safety_note",
        "interests", "avoidances", "pace",
    ]
    for key in required_keys:
        assert key in ctx, f"Missing key: {key}"


def test_context_dict_extracts_location_from_packet(
    hagia_sophia_packet: ContextPacket,
    hagia_sophia_context_rules: dict,
) -> None:
    ctx = build_context_dict(hagia_sophia_packet, hagia_sophia_context_rules)
    assert ctx["latitude"] == 41.0086
    assert ctx["longitude"] == 28.9802


def test_context_dict_fatigue_comes_from_context_rules(
    hagia_sophia_packet: ContextPacket,
    hagia_sophia_context_rules: dict,
) -> None:
    ctx = build_context_dict(hagia_sophia_packet, hagia_sophia_context_rules)
    assert ctx["fatigue_level"] == "moderate"


def test_context_dict_interests_joined_as_string(
    hagia_sophia_packet: ContextPacket,
    hagia_sophia_context_rules: dict,
) -> None:
    ctx = build_context_dict(hagia_sophia_packet, hagia_sophia_context_rules)
    assert "history" in ctx["interests"]
    assert "architecture" in ctx["interests"]


def test_context_dict_missing_weather_uses_unknown() -> None:
    packet = ContextPacket.model_validate({
        "user_id": "u1", "session_id": "s1", "request_id": "r1",
        "timestamp": "2026-01-01T00:00:00Z",
        "input": {"modality": "voice", "text": "hello"},
        "location": {"latitude": 0.0, "longitude": 0.0},
        "physical": {"time_of_day": "10:00"},
    })
    ctx = build_context_dict(packet, {})
    assert ctx["weather_condition"] == "unknown"
    assert ctx["temperature_c"] == "unknown"


def test_context_dict_missing_preferences_uses_defaults() -> None:
    packet = ContextPacket.model_validate({
        "user_id": "u1", "session_id": "s1", "request_id": "r1",
        "timestamp": "2026-01-01T00:00:00Z",
        "input": {"modality": "voice", "text": "hello"},
        "location": {"latitude": 0.0, "longitude": 0.0},
        "physical": {"time_of_day": "10:00"},
    })
    ctx = build_context_dict(packet, {})
    assert ctx["interests"] == "not specified"
    assert ctx["avoidances"] == "none"
    assert ctx["pace"] == "moderate"


# ── build_system_prompt ───────────────────────────────────────────────────────

def test_informational_prompt_contains_informational_block(
    hagia_sophia_packet: ContextPacket,
    hagia_sophia_context_rules: dict,
) -> None:
    ctx = build_context_dict(hagia_sophia_packet, hagia_sophia_context_rules)
    prompt = build_system_prompt("informational", ctx)

    assert "INFORMATIONAL" in prompt
    assert "COMPANION" not in prompt


def test_companion_prompt_contains_companion_block(
    voice_tired_packet: ContextPacket,
    voice_tired_context_rules: dict,
) -> None:
    ctx = build_context_dict(voice_tired_packet, voice_tired_context_rules)
    prompt = build_system_prompt("companion", ctx)

    assert "COMPANION" in prompt
    assert "INFORMATIONAL" not in prompt


def test_informational_prompt_contains_latitude(
    hagia_sophia_packet: ContextPacket,
    hagia_sophia_context_rules: dict,
) -> None:
    ctx = build_context_dict(hagia_sophia_packet, hagia_sophia_context_rules)
    prompt = build_system_prompt("informational", ctx)

    assert "41.0086" in prompt


def test_informational_prompt_contains_moderate_fatigue(
    hagia_sophia_packet: ContextPacket,
    hagia_sophia_context_rules: dict,
) -> None:
    # 6200 steps → moderate fatigue
    ctx = build_context_dict(hagia_sophia_packet, hagia_sophia_context_rules)
    prompt = build_system_prompt("informational", ctx)

    assert "moderate" in prompt


def test_prompt_contains_shared_preamble_identity(
    hagia_sophia_packet: ContextPacket,
    hagia_sophia_context_rules: dict,
) -> None:
    ctx = build_context_dict(hagia_sophia_packet, hagia_sophia_context_rules)
    prompt = build_system_prompt("informational", ctx)

    assert "A.C.T.I.V.E." in prompt


def test_prompt_contains_user_interests(
    hagia_sophia_packet: ContextPacket,
    hagia_sophia_context_rules: dict,
) -> None:
    ctx = build_context_dict(hagia_sophia_packet, hagia_sophia_context_rules)
    prompt = build_system_prompt("informational", ctx)

    assert "history" in prompt
    assert "architecture" in prompt


# ── build_conversation_history ────────────────────────────────────────────────

def test_history_uses_assistant_role(
    hagia_sophia_packet: ContextPacket,
) -> None:
    history = build_conversation_history(hagia_sophia_packet)

    roles = [turn["role"] for turn in history]
    assert "assistant" in roles
    assert "model" not in roles


def test_history_preserves_user_role(
    hagia_sophia_packet: ContextPacket,
) -> None:
    history = build_conversation_history(hagia_sophia_packet)

    roles = [turn["role"] for turn in history]
    assert "user" in roles


def test_history_has_correct_content_structure(
    hagia_sophia_packet: ContextPacket,
) -> None:
    history = build_conversation_history(hagia_sophia_packet)

    for turn in history:
        assert "content" in turn
        assert isinstance(turn["content"], str)


def test_history_preserves_text_content(
    hagia_sophia_packet: ContextPacket,
) -> None:
    history = build_conversation_history(hagia_sophia_packet)

    all_text = " ".join(t["content"] for t in history)
    assert "Sultanahmet" in all_text


def test_empty_history_returns_empty_list() -> None:
    packet = ContextPacket.model_validate({
        "user_id": "u1", "session_id": "s1", "request_id": "r1",
        "timestamp": "2026-01-01T00:00:00Z",
        "input": {"modality": "voice", "text": "hello"},
        "location": {"latitude": 0.0, "longitude": 0.0},
        "physical": {"time_of_day": "10:00"},
        "history": [],
    })
    assert build_conversation_history(packet) == []


# ── Constants sanity checks ───────────────────────────────────────────────────

def test_shared_preamble_contains_all_placeholders() -> None:
    required_placeholders = [
        "{latitude}", "{longitude}", "{time_of_day}", "{weather_condition}",
        "{temperature_c}", "{step_count}", "{fatigue_level}", "{safety_note}",
        "{interests}", "{avoidances}", "{pace}",
    ]
    for placeholder in required_placeholders:
        assert placeholder in SHARED_PREAMBLE, f"Missing placeholder: {placeholder}"


def test_informational_block_label_present() -> None:
    assert "INFORMATIONAL" in INFORMATIONAL_BLOCK


def test_companion_block_label_present() -> None:
    assert "COMPANION" in COMPANION_BLOCK


# ── extract_recently_mentioned_place_ids ──────────────────────────────────────

def _packet_with_history(history: list[dict]) -> ContextPacket:
    return ContextPacket.model_validate({
        "user_id": "u1", "session_id": "s1", "request_id": "r1",
        "timestamp": "2026-01-01T00:00:00Z",
        "input": {"modality": "voice", "text": "hi"},
        "location": {"latitude": 0.0, "longitude": 0.0},
        "physical": {"time_of_day": "10:00"},
        "history": history,
    })


def test_extract_recent_ids_finds_place_ids_in_assistant_turns() -> None:
    packet = _packet_with_history([
        {"role": "user", "text": "where?"},
        {"role": "assistant", "text": "Check out ChIJJxwBkr65yhQRrk9EN29vbiM — lovely spot."},
    ])
    assert extract_recently_mentioned_place_ids(packet) == ["ChIJJxwBkr65yhQRrk9EN29vbiM"]


def test_extract_recent_ids_ignores_user_turns() -> None:
    packet = _packet_with_history([
        {"role": "user", "text": "I went to ChIJuser0000000000000000000"},
        {"role": "assistant", "text": "Nice."},
    ])
    assert extract_recently_mentioned_place_ids(packet) == []


def test_extract_recent_ids_dedupes_and_preserves_order() -> None:
    packet = _packet_with_history([
        {"role": "assistant", "text": "Try ChIJaaa1111111111111 first."},
        {"role": "assistant", "text": "Also ChIJbbb2222222222222 and ChIJaaa1111111111111 again."},
    ])
    assert extract_recently_mentioned_place_ids(packet) == [
        "ChIJaaa1111111111111",
        "ChIJbbb2222222222222",
    ]


def test_context_dict_includes_recently_mentioned(
    hagia_sophia_packet: ContextPacket,
    hagia_sophia_context_rules: dict,
) -> None:
    ctx = build_context_dict(hagia_sophia_packet, hagia_sophia_context_rules)
    assert "recently_mentioned_place_ids" in ctx


# ── EMOTION_TAG_INSTRUCTION — Phase B mode gating ────────────────────────────

_TAG_MARKER = "[laughs]"  # appears in EMOTION_TAG_INSTRUCTION; cheap identifier


def test_emotion_tag_instruction_appended_in_companion_prompt(
    voice_tired_packet: ContextPacket,
    voice_tired_context_rules: dict,
) -> None:
    ctx = build_context_dict(voice_tired_packet, voice_tired_context_rules)
    prompt = build_system_prompt("companion", ctx)
    assert _TAG_MARKER in prompt
    assert "SPOKEN EXPRESSIVITY" in prompt


def test_emotion_tag_instruction_appended_in_monitor_prompt(
    voice_tired_packet: ContextPacket,
    voice_tired_context_rules: dict,
) -> None:
    ctx = build_context_dict(voice_tired_packet, voice_tired_context_rules)
    prompt = build_system_prompt("monitor", ctx)
    assert _TAG_MARKER in prompt
    assert "SPOKEN EXPRESSIVITY" in prompt


def test_emotion_tag_instruction_absent_in_informational_prompt(
    hagia_sophia_packet: ContextPacket,
    hagia_sophia_context_rules: dict,
) -> None:
    ctx = build_context_dict(hagia_sophia_packet, hagia_sophia_context_rules)
    prompt = build_system_prompt("informational", ctx)
    assert _TAG_MARKER not in prompt
    assert "SPOKEN EXPRESSIVITY" not in prompt


def test_emotion_tag_instruction_absent_in_safety_prompt(
    hagia_sophia_packet: ContextPacket,
    hagia_sophia_context_rules: dict,
) -> None:
    ctx = build_context_dict(hagia_sophia_packet, hagia_sophia_context_rules)
    prompt = build_system_prompt("safety", ctx)
    assert _TAG_MARKER not in prompt
    assert "SPOKEN EXPRESSIVITY" not in prompt


def test_emotion_tag_instruction_lists_all_sixteen_whitelisted_tags() -> None:
    # Keep the prompt whitelist in sync with EMOTION_TAGS in runner.py.
    from app.agent.runner import EMOTION_TAGS
    for tag in EMOTION_TAGS:
        assert f"[{tag}]" in EMOTION_TAG_INSTRUCTION, f"missing [{tag}] in instruction"


# ── Phase C — profile-sourced context dict ───────────────────────────────────

def _phase_c_profile_row():
    from app.models.db_models import UserProfileRow
    return UserProfileRow(
        user_id="usr_mert_42",
        interests=["byzantine_history", "vinyl_records"],
        avoidances=["crowded_places"],
        pace_preference="slow",
        health_conditions=["knee_injury"],
        dietary_needs=["vegetarian"],
        likes=["rooftop_views", "third_wave_coffee"],
        dislikes=["loud_music", "tourist_traps"],
        voice="Kore",
    )


def test_context_dict_sources_interests_from_profile_when_provided(
    hagia_sophia_packet: ContextPacket,
    hagia_sophia_context_rules: dict,
) -> None:
    profile = _phase_c_profile_row()
    ctx = build_context_dict(
        hagia_sophia_packet, hagia_sophia_context_rules, profile=profile,
    )
    # Profile interests override packet.preferences.interests
    assert "byzantine_history" in ctx["interests"]
    assert "vinyl_records" in ctx["interests"]
    # The packet's own interests (history / architecture / street_food) are
    # NOT used when profile is present.
    assert "street_food" not in ctx["interests"]


def test_context_dict_falls_back_to_packet_when_profile_is_none(
    hagia_sophia_packet: ContextPacket,
    hagia_sophia_context_rules: dict,
) -> None:
    ctx = build_context_dict(
        hagia_sophia_packet, hagia_sophia_context_rules, profile=None,
    )
    # Defensive fallback path — uses packet.preferences as before.
    assert "history" in ctx["interests"]


def test_context_dict_includes_phase_c_personalisation_fields(
    hagia_sophia_packet: ContextPacket,
    hagia_sophia_context_rules: dict,
) -> None:
    profile = _phase_c_profile_row()
    ctx = build_context_dict(
        hagia_sophia_packet, hagia_sophia_context_rules, profile=profile,
    )
    assert "knee_injury" in ctx["health_conditions"]
    assert "vegetarian" in ctx["dietary_needs"]
    assert "rooftop_views" in ctx["likes"]
    assert "loud_music" in ctx["dislikes"]


def test_phase_c_fields_default_to_none_string_when_profile_absent(
    hagia_sophia_packet: ContextPacket,
    hagia_sophia_context_rules: dict,
) -> None:
    ctx = build_context_dict(
        hagia_sophia_packet, hagia_sophia_context_rules, profile=None,
    )
    assert ctx["health_conditions"] == "none"
    assert ctx["dietary_needs"] == "none"
    assert ctx["likes"] == "none"
    assert ctx["dislikes"] == "none"


def test_shared_preamble_renders_with_full_profile_context(
    hagia_sophia_packet: ContextPacket,
    hagia_sophia_context_rules: dict,
) -> None:
    profile = _phase_c_profile_row()
    ctx = build_context_dict(
        hagia_sophia_packet, hagia_sophia_context_rules, profile=profile,
    )
    # New SHARED_PREAMBLE placeholders all resolve without KeyError
    prompt = build_system_prompt("companion", ctx)
    assert "knee_injury" in prompt
    assert "vegetarian" in prompt
    assert "rooftop_views" in prompt
    assert "loud_music" in prompt
    assert "byzantine_history" in prompt
