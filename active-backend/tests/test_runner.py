"""
Tests for AgentRunner helpers.

clean_for_tts and extract_map_pins are pure functions — no mocks needed.
AgentRunner.run() integration is covered in test_routes.py (Prompt 12).
"""
import pytest

from app.agent.runner import (
    _MAX_TTS_CHARS,
    clean_for_tts,
    extract_map_pins,
    extract_tts_text,
    unwrap_json_reply,
)
from app.models.agent_response import MapPin


# ── clean_for_tts — markdown stripping ───────────────────────────────────────

def test_clean_for_tts_strips_bold() -> None:
    assert clean_for_tts("This is **bold** text.") == "This is bold text."


def test_clean_for_tts_strips_italic() -> None:
    assert clean_for_tts("This is *italic* text.") == "This is italic text."


def test_clean_for_tts_strips_bold_underscore() -> None:
    assert clean_for_tts("This is __bold__ text.") == "This is bold text."


def test_clean_for_tts_strips_inline_code() -> None:
    result = clean_for_tts("Call the `execute()` method.")
    assert "`" not in result


def test_clean_for_tts_strips_markdown_header() -> None:
    result = clean_for_tts("## Hagia Sophia\nBuilt in 537 AD.")
    assert "##" not in result
    assert "Hagia Sophia" in result


def test_clean_for_tts_strips_links_keeps_text() -> None:
    result = clean_for_tts("Visit [Hagia Sophia](https://example.com) today.")
    assert "Hagia Sophia" in result
    assert "https://" not in result
    assert "[" not in result


def test_clean_for_tts_strips_bare_urls() -> None:
    result = clean_for_tts("More info at https://maps.google.com/place/xyz.")
    assert "https://" not in result


def test_clean_for_tts_strips_markdown_images() -> None:
    result = clean_for_tts("Here is an image: ![Hagia Sophia](https://img.example.com/hs.jpg)")
    assert "![" not in result
    assert "https://" not in result


# ── clean_for_tts — list conversion ──────────────────────────────────────────

def test_clean_for_tts_strips_bullet_points() -> None:
    text = "Options:\n- Visit the mosque\n- Try street food\n- See the cistern"
    result = clean_for_tts(text)
    assert "- " not in result
    assert "Visit the mosque" in result


def test_clean_for_tts_strips_numbered_lists() -> None:
    text = "Steps:\n1. Go left\n2. Cross the street\n3. Enter the gate"
    result = clean_for_tts(text)
    assert "1." not in result
    assert "Go left" in result


# ── clean_for_tts — other formatting ─────────────────────────────────────────

def test_clean_for_tts_replaces_em_dash_with_comma() -> None:
    result = clean_for_tts("It was built in 537 AD — the largest dome at the time.")
    assert "—" not in result
    assert "," in result


def test_clean_for_tts_collapses_multiple_newlines() -> None:
    result = clean_for_tts("First paragraph.\n\nSecond paragraph.\n\n\nThird.")
    assert "\n" not in result


def test_clean_for_tts_collapses_multiple_spaces() -> None:
    result = clean_for_tts("Too   many    spaces here.")
    assert "  " not in result


def test_clean_for_tts_adds_period_if_missing_punctuation() -> None:
    result = clean_for_tts("This sentence has no punctuation at the end")
    assert result.endswith(".")


def test_clean_for_tts_preserves_existing_question_mark() -> None:
    result = clean_for_tts("Are you enjoying the view?")
    assert result.endswith("?")


def test_clean_for_tts_preserves_existing_exclamation() -> None:
    result = clean_for_tts("What a stunning building!")
    assert result.endswith("!")


# ── clean_for_tts — plain text passthrough ───────────────────────────────────

def test_clean_for_tts_plain_text_passes_through_unchanged() -> None:
    plain = "The Hagia Sophia was built in 537 AD as a cathedral."
    assert clean_for_tts(plain) == plain


def test_clean_for_tts_empty_string_returns_empty() -> None:
    assert clean_for_tts("") == ""


# ── clean_for_tts — abbreviation expansion ───────────────────────────────────

def test_clean_for_tts_expands_blvd() -> None:
    result = clean_for_tts("Walk down Istiklal Blvd. toward Taksim.")
    assert "Blvd." not in result
    assert "Boulevard" in result


def test_clean_for_tts_expands_approx() -> None:
    result = clean_for_tts("It takes approx. 10 minutes to walk there.")
    assert "approx." not in result
    assert "approximately" in result


# ── extract_map_pins ──────────────────────────────────────────────────────────

def test_extract_map_pins_creates_pin_from_place_tool_result() -> None:
    tool_results = [
        {
            "tool": "get_place_details",
            "args": {"place_id": "ChIJy5JKYE65yhQRbNhkMtBBv2M"},
            "result": {
                "name": "Hagia Sophia",
                "latitude": 41.0086,
                "longitude": 28.9802,
            },
        }
    ]
    pins = extract_map_pins("", tool_results)

    assert len(pins) == 1
    assert pins[0].place_id == "ChIJy5JKYE65yhQRbNhkMtBBv2M"
    assert pins[0].label == "Hagia Sophia"
    assert pins[0].latitude == 41.0086
    assert pins[0].longitude == 28.9802


def test_extract_map_pins_empty_when_no_tools_called() -> None:
    pins = extract_map_pins("Some response text with no tool calls.", [])
    assert pins == []


def test_extract_map_pins_ignores_non_places_tools() -> None:
    tool_results = [
        {"tool": "evaluate_context_rules", "args": {}, "result": {"fatigue_level": "high"}},
        {"tool": "get_user_profile", "args": {"user_id": "u1"}, "result": {"interests": []}},
    ]
    pins = extract_map_pins("", tool_results)
    assert pins == []


def test_extract_map_pins_skips_error_results() -> None:
    tool_results = [
        {
            "tool": "get_place_details",
            "args": {"place_id": "ChIJbad"},
            "result": {"error": "place_not_found"},
        }
    ]
    pins = extract_map_pins("", tool_results)
    assert pins == []


def test_extract_map_pins_deduplicates_same_place_id() -> None:
    tool_results = [
        {
            "tool": "get_place_details",
            "args": {"place_id": "ChIJabc"},
            "result": {"name": "Blue Mosque", "latitude": 41.005, "longitude": 28.976},
        },
        {
            "tool": "get_place_details",
            "args": {"place_id": "ChIJabc"},
            "result": {"name": "Blue Mosque", "latitude": 41.005, "longitude": 28.976},
        },
    ]
    pins = extract_map_pins("", tool_results)
    assert len(pins) == 1


def test_extract_map_pins_multiple_distinct_places() -> None:
    tool_results = [
        {
            "tool": "get_place_details",
            "args": {"place_id": "ChIJplace1"},
            "result": {"name": "Hagia Sophia", "latitude": 41.0086, "longitude": 28.9802},
        },
        {
            "tool": "get_place_details",
            "args": {"place_id": "ChIJplace2"},
            "result": {"name": "Blue Mosque", "latitude": 41.005, "longitude": 28.976},
        },
    ]
    pins = extract_map_pins("", tool_results)
    assert len(pins) == 2
    place_ids = {p.place_id for p in pins}
    assert "ChIJplace1" in place_ids
    assert "ChIJplace2" in place_ids


# ── unwrap_json_reply ────────────────────────────────────────────────────────

def test_unwrap_json_reply_passes_plain_text_through() -> None:
    assert unwrap_json_reply("Hello, welcome to Istanbul.") == "Hello, welcome to Istanbul."


def test_unwrap_json_reply_extracts_reply_text_field() -> None:
    raw = '{"reply_text": "The Hagia Sophia was built in 537 AD.", "tts_text": "short"}'
    assert unwrap_json_reply(raw) == "The Hagia Sophia was built in 537 AD."


def test_unwrap_json_reply_extracts_reply_field() -> None:
    raw = '{"reply": "Welcome back!"}'
    assert unwrap_json_reply(raw) == "Welcome back!"


def test_unwrap_json_reply_returns_original_on_unrecognized_json() -> None:
    raw = '{"unrelated_key": 42}'
    assert unwrap_json_reply(raw) == raw


def test_unwrap_json_reply_handles_malformed_json() -> None:
    raw = '{this is not valid json'
    assert unwrap_json_reply(raw) == raw


# ── clean_for_tts — enhanced conciseness ─────────────────────────────────────

def test_clean_for_tts_removes_non_practical_parenthetical() -> None:
    text = "The Hagia Sophia (built in 537 AD) is stunning."
    result = clean_for_tts(text)
    assert "(built in 537 AD)" not in result
    assert "Hagia Sophia" in result
    assert "stunning" in result


def test_clean_for_tts_preserves_practical_parenthetical() -> None:
    text = "The museum (closed Mondays) is worth visiting."
    result = clean_for_tts(text)
    assert "closed Mondays" in result


def test_clean_for_tts_strips_filler_interestingly() -> None:
    text = "Interestingly, this building is over 1000 years old."
    result = clean_for_tts(text)
    assert "Interestingly" not in result
    assert "1000 years old" in result


def test_clean_for_tts_strips_filler_worth_noting() -> None:
    text = "It's worth noting that the doors close at 5pm."
    result = clean_for_tts(text)
    assert "worth noting" not in result
    assert "doors close at 5pm" in result


def test_clean_for_tts_removes_emoji() -> None:
    text = "Welcome to Istanbul! \U0001f54c You'll love it here."
    result = clean_for_tts(text)
    assert "\U0001f54c" not in result
    assert "Welcome to Istanbul" in result


def test_clean_for_tts_truncates_to_three_sentences() -> None:
    text = "Sentence one. Sentence two. Sentence three. Sentence four. Sentence five."
    result = clean_for_tts(text)
    assert "Sentence four" not in result
    assert "Sentence three" in result


def test_clean_for_tts_respects_character_limit() -> None:
    long = "A" * 150 + ". " + "B" * 150 + ". " + "C" * 150 + "."
    result = clean_for_tts(long)
    assert len(result) <= _MAX_TTS_CHARS + 1


# ── extract_tts_text ─────────────────────────────────────────────────────────


def test_extract_tts_text_parses_inline_block() -> None:
    raw = (
        "The Hagia Sophia was built in 537 AD as a cathedral. The dome held "
        "the record for largest in the world for nearly a thousand years.\n"
        "<tts>The Hagia Sophia, built in 537 AD, held the record for "
        "world's largest dome for nearly a thousand years.</tts>"
    )
    reply_text, tts_text = extract_tts_text(raw)
    assert "<tts>" not in reply_text
    assert "</tts>" not in reply_text
    assert "Hagia Sophia" in reply_text
    assert "dome" in tts_text
    assert "<tts>" not in tts_text


def test_extract_tts_text_falls_back_to_clean_for_tts_when_no_block() -> None:
    raw = "Visit [Hagia Sophia](https://example.com) — it's stunning."
    reply_text, tts_text = extract_tts_text(raw)
    assert reply_text == raw.strip()
    # Falls back through clean_for_tts: link text kept, URL stripped, em-dash replaced
    assert "Hagia Sophia" in tts_text
    assert "https://" not in tts_text
    assert "—" not in tts_text


def test_extract_tts_text_handles_multiline_block() -> None:
    raw = (
        "Long visible reply here.\n"
        "<tts>First spoken line.\nSecond spoken line.</tts>"
    )
    reply_text, tts_text = extract_tts_text(raw)
    assert reply_text == "Long visible reply here."
    # Multi-line content collapses to single-line, two sentences preserved
    assert "First spoken line" in tts_text
    assert "Second spoken line" in tts_text
    assert "\n" not in tts_text


def test_extract_tts_text_preserves_bracketed_emotion_markers() -> None:
    # Phase B: backend doesn't emit these yet, but the extractor must not eat them.
    raw = (
        "Welcome to Istanbul.\n"
        "<tts>[warmly] Welcome to Istanbul. [softly] It's good to have you here.</tts>"
    )
    _, tts_text = extract_tts_text(raw)
    assert "[warmly]" in tts_text
    assert "[softly]" in tts_text


def test_extract_tts_text_caps_oversized_block_to_three_sentences() -> None:
    raw = (
        "Visible reply.\n"
        "<tts>One. Two. Three. Four. Five.</tts>"
    )
    _, tts_text = extract_tts_text(raw)
    # _finalize_tts_text enforces _MAX_TTS_SENTENCES = 3
    assert "Four" not in tts_text
    assert "Three" in tts_text


def test_extract_tts_text_empty_block_falls_back_gracefully() -> None:
    raw = "Visible reply. <tts></tts>"
    reply_text, tts_text = extract_tts_text(raw)
    assert "<tts>" not in reply_text
    assert tts_text == ""


def test_extract_tts_text_case_insensitive_tag() -> None:
    raw = "Visible. <TTS>Spoken version.</TTS>"
    _, tts_text = extract_tts_text(raw)
    assert "Spoken version" in tts_text
