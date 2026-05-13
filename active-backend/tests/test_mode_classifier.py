"""
Tests for classify_mode().

Pure logic — no I/O, no mocks needed. TESTING.md minimum: 10 tests.
We cover every rule in the chain plus edge cases and the default.
"""
import json
from pathlib import Path

import pytest

from app.agent.mode_classifier import classify_mode
from app.models.context_packet import ContextPacket

PACKETS_DIR = Path(__file__).parent / "dummy_packets"


# ── Helper ────────────────────────────────────────────────────────────────────

def make_packet(
    modality: str = "voice",
    text: str = "",
    history: list[dict] | None = None,
    safety_routing: bool | None = None,
) -> ContextPacket:
    payload: dict = {
        "user_id": "usr_test",
        "session_id": "sess_test",
        "request_id": "req_test",
        "timestamp": "2026-04-12T15:00:00Z",
        "input": {"modality": modality, "text": text},
        "location": {"latitude": 41.0086, "longitude": 28.9802},
        "physical": {"time_of_day": "15:00"},
        "history": history or [],
    }
    if safety_routing is not None:
        payload["preferences"] = {"safety_routing": safety_routing}
    return ContextPacket.model_validate(payload)


def make_history(n: int) -> list[dict]:
    """Build n alternating user/assistant history turns."""
    turns = []
    for i in range(n):
        role = "user" if i % 2 == 0 else "assistant"
        turns.append({"role": role, "text": f"Turn {i}"})
    return turns


# ── Rule 1 & 2: AR tap ────────────────────────────────────────────────────────

def test_ar_tap_no_text_is_informational() -> None:
    packet = make_packet(modality="ar_tap", text="")
    assert classify_mode(packet) == "informational"


def test_ar_tap_with_question_is_informational() -> None:
    packet = make_packet(modality="ar_tap", text="when was this built?")
    assert classify_mode(packet) == "informational"


def test_ar_tap_with_whitespace_only_is_informational() -> None:
    packet = make_packet(modality="ar_tap", text="   ")
    assert classify_mode(packet) == "informational"


# ── Rule 2: Auto modality ─────────────────────────────────────────────────────

def test_auto_modality_is_monitor() -> None:
    packet = make_packet(modality="auto", text="user_idle_5min")
    assert classify_mode(packet) == "monitor"


# ── Rule 3: Safety keywords ──────────────────────────────────────────────────

def test_is_it_safe_here_at_night_is_safety() -> None:
    packet = make_packet(text="Is it safe to walk here at night?")
    assert classify_mode(packet) == "safety"


def test_dangerous_area_is_safety() -> None:
    packet = make_packet(text="This area looks dangerous")
    assert classify_mode(packet) == "safety"


def test_crime_keyword_is_safety() -> None:
    packet = make_packet(text="Is there much crime around here?")
    assert classify_mode(packet) == "safety"


def test_sketchy_street_is_safety() -> None:
    packet = make_packet(text="This street feels sketchy")
    assert classify_mode(packet) == "safety"


def test_walking_alone_is_safety() -> None:
    packet = make_packet(text="I'm walking alone, should I be worried?")
    assert classify_mode(packet) == "safety"


def test_pickpocket_is_safety() -> None:
    packet = make_packet(text="Are there pickpockets in this area?")
    assert classify_mode(packet) == "safety"


# ── Rule 4: Short factual questions ──────────────────────────────────────────

def test_what_is_blue_mosque_is_informational() -> None:
    packet = make_packet(text="What is the Blue Mosque?")
    assert classify_mode(packet) == "informational"


def test_where_is_grand_bazaar_is_informational() -> None:
    packet = make_packet(text="Where is the Grand Bazaar?")
    assert classify_mode(packet) == "informational"


def test_when_does_it_open_is_informational() -> None:
    packet = make_packet(text="When does it open?")
    assert classify_mode(packet) == "informational"


def test_how_far_is_the_cistern_is_informational() -> None:
    packet = make_packet(text="How far is the Basilica Cistern from here?")
    assert classify_mode(packet) == "informational"


def test_nearest_bathroom_is_informational() -> None:
    packet = make_packet(text="Where is the nearest bathroom?")
    assert classify_mode(packet) == "informational"


# ── Rule 5: Emotional / personal signals ─────────────────────────────────────

def test_tired_and_hungry_is_companion() -> None:
    packet = make_packet(text="I'm tired and hungry, any suggestions for a cozy place?")
    assert classify_mode(packet) == "companion"


def test_personal_recommendation_request_is_companion() -> None:
    packet = make_packet(text="What should I visit next?")
    assert classify_mode(packet) == "companion"


def test_tell_me_about_neighbourhood_is_companion() -> None:
    packet = make_packet(text="Tell me about the history of this neighborhood, I'm really curious")
    assert classify_mode(packet) == "companion"


def test_recommend_signal_is_companion() -> None:
    packet = make_packet(text="Can you recommend something to eat around here?")
    assert classify_mode(packet) == "companion"


# ── Rule 6: Long conversation history ────────────────────────────────────────

def test_five_turn_history_with_twelve_word_message_is_companion() -> None:
    packet = make_packet(
        text="I think this part of the city has a really interesting atmosphere",
        history=make_history(5),
    )
    assert classify_mode(packet) == "companion"


def test_four_turn_history_short_message_is_informational() -> None:
    # history >= 4 but word_count <= 10 → does NOT trigger Rule 6
    packet = make_packet(
        text="What is that?",
        history=make_history(4),
    )
    assert classify_mode(packet) == "informational"


def test_three_turn_history_does_not_trigger_rule_6() -> None:
    # history < 4 → Rule 6 doesn't fire, falls to default (companion)
    packet = make_packet(
        text="I really enjoyed walking through this street today",
        history=make_history(3),
    )
    assert classify_mode(packet) == "companion"


# ── Rule 7: Long message ──────────────────────────────────────────────────────

def test_long_message_over_25_words_is_companion() -> None:
    long_text = (
        "I have been walking all afternoon exploring the old city and I must say "
        "the architecture here is absolutely breathtaking and unlike anything I have ever seen before"
    )
    assert len(long_text.split()) > 25
    packet = make_packet(text=long_text)
    assert classify_mode(packet) == "companion"


# ── Rule 3: Recommendation keywords ─────────────────────────────────────────

def test_find_food_nearby_is_companion() -> None:
    packet = make_packet(text="find me some good food nearby")
    assert classify_mode(packet) == "companion"


def test_suggest_places_is_companion() -> None:
    packet = make_packet(text="Can you suggest a quiet café?")
    assert classify_mode(packet) == "companion"


def test_where_should_i_go_is_companion() -> None:
    packet = make_packet(text="Where should I go next?")
    assert classify_mode(packet) == "companion"


# ── Default ───────────────────────────────────────────────────────────────────

def test_short_hello_defaults_to_companion() -> None:
    packet = make_packet(text="hello")
    assert classify_mode(packet) == "companion"


def test_empty_text_voice_defaults_to_companion() -> None:
    packet = make_packet(modality="voice", text="")
    assert classify_mode(packet) == "companion"


# ── Real dummy packets ────────────────────────────────────────────────────────

def test_hagia_sophia_ar_tap_packet_is_informational() -> None:
    with open(PACKETS_DIR / "istanbul_hagia_sophia.json") as f:
        data = json.load(f)
    packet = ContextPacket.model_validate(data)
    assert classify_mode(packet) == "informational"


def test_voice_tired_packet_is_companion() -> None:
    with open(PACKETS_DIR / "istanbul_voice_tired.json") as f:
        data = json.load(f)
    packet = ContextPacket.model_validate(data)
    assert classify_mode(packet) == "companion"


# ── Route safety keywords ────────────────────────────────────────────────────


def test_safest_way_to_walk_is_safety() -> None:
    packet = make_packet(text="What's the safest way to walk to the Grand Bazaar?")
    assert classify_mode(packet) == "safety"


def test_safe_route_to_hotel_is_safety() -> None:
    packet = make_packet(text="Is there a safe route to my hotel?")
    assert classify_mode(packet) == "safety"


def test_safest_route_at_night_is_safety() -> None:
    packet = make_packet(text="What is the safest route back at night?")
    assert classify_mode(packet) == "safety"


def test_walk_safely_is_safety() -> None:
    packet = make_packet(text="How can I walk safely to the metro?")
    assert classify_mode(packet) == "safety"


def test_safe_path_is_safety() -> None:
    packet = make_packet(text="Is there a safe path to Taksim Square?")
    assert classify_mode(packet) == "safety"


def test_safe_route_packet_is_safety() -> None:
    with open(PACKETS_DIR / "istanbul_safe_route.json") as f:
        data = json.load(f)
    packet = ContextPacket.model_validate(data)
    assert classify_mode(packet) == "safety"


# ── safety_routing toggle ────────────────────────────────────────────────────


def test_safety_keyword_with_safety_routing_disabled_routes_to_companion() -> None:
    """Toggle-OFF contract: safety-flavored questions stay in companion mode
    so the user is never surprised with a SafetyAgent response after opting out."""
    packet = make_packet(text="Is it safe to walk here at night?", safety_routing=False)
    assert classify_mode(packet) == "companion"


def test_safety_route_phrasing_with_safety_routing_disabled_routes_to_companion() -> None:
    """A "safest route" / "walk safely" ask must NOT escape to safety mode
    when the user has disabled safety routing — companion is responsible
    for the route_intent path the Flutter client uses to draw the polyline.

    The phrasing here intentionally avoids the factual-starter rule
    ("what is", "where is", ...) so the test exercises the safety-keyword
    gate rather than getting short-circuited into informational mode.
    """
    packet = make_packet(
        text="Walk me safely to the Grand Bazaar from here",
        safety_routing=False,
    )
    assert classify_mode(packet) == "companion"


def test_safety_keyword_with_safety_routing_enabled_still_routes_to_safety() -> None:
    """Sanity guard so the toggle gate above does not regress the default."""
    packet = make_packet(text="Is it safe to walk here at night?", safety_routing=True)
    assert classify_mode(packet) == "safety"


def test_route_question_without_preferences_defaults_to_safety_when_keyword_present() -> None:
    """preferences=None must behave like safety_routing=True (Phase C default)."""
    packet = make_packet(text="Is there a safe route to my hotel?")
    assert packet.preferences is None
    assert classify_mode(packet) == "safety"
