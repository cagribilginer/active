"""
Tests for AgentRunner helpers.

clean_for_tts and extract_ar_overlays are pure functions — no mocks needed.
AgentRunner.run() integration is covered in test_routes.py (Prompt 12).
"""
import pytest

from app.agent.runner import clean_for_tts, extract_ar_overlays
from app.models.agent_response import ArOverlay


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


# ── extract_ar_overlays ───────────────────────────────────────────────────────

def test_extract_ar_overlays_creates_overlay_from_place_tool_result() -> None:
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
    overlays = extract_ar_overlays("", tool_results)

    assert len(overlays) == 1
    assert overlays[0].place_id == "ChIJy5JKYE65yhQRbNhkMtBBv2M"
    assert overlays[0].label == "Hagia Sophia"
    assert overlays[0].latitude == 41.0086
    assert overlays[0].longitude == 28.9802


def test_extract_ar_overlays_empty_when_no_tools_called() -> None:
    overlays = extract_ar_overlays("Some response text with no tool calls.", [])
    assert overlays == []


def test_extract_ar_overlays_ignores_non_places_tools() -> None:
    tool_results = [
        {"tool": "evaluate_context_rules", "args": {}, "result": {"fatigue_level": "high"}},
        {"tool": "get_user_profile", "args": {"user_id": "u1"}, "result": {"interests": []}},
    ]
    overlays = extract_ar_overlays("", tool_results)
    assert overlays == []


def test_extract_ar_overlays_skips_error_results() -> None:
    tool_results = [
        {
            "tool": "get_place_details",
            "args": {"place_id": "ChIJbad"},
            "result": {"error": "place_not_found"},
        }
    ]
    overlays = extract_ar_overlays("", tool_results)
    assert overlays == []


def test_extract_ar_overlays_deduplicates_same_place_id() -> None:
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
    overlays = extract_ar_overlays("", tool_results)
    assert len(overlays) == 1


def test_extract_ar_overlays_multiple_distinct_places() -> None:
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
    overlays = extract_ar_overlays("", tool_results)
    assert len(overlays) == 2
    place_ids = {o.place_id for o in overlays}
    assert "ChIJplace1" in place_ids
    assert "ChIJplace2" in place_ids
