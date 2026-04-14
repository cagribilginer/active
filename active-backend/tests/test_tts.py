"""
Thorough tests for clean_for_tts() TTS post-processing.

Complements the basic smoke tests in test_runner.py with combined inputs,
multi-paragraph collapse, and full abbreviation coverage.
"""
import pytest

from app.agent.runner import clean_for_tts


# ── Markdown stripping ────────────────────────────────────────────────────────

def test_strips_bold() -> None:
    assert clean_for_tts("Visit **Hagia Sophia** today.") == "Visit Hagia Sophia today."


def test_strips_italic() -> None:
    assert clean_for_tts("It was *magnificent*.") == "It was magnificent."


def test_strips_bold_italic_combined() -> None:
    result = clean_for_tts("The **Blue Mosque** is *also* called *Sultanahmet Camii*.")
    assert "**" not in result
    assert "*" not in result
    assert "Blue Mosque" in result
    assert "also" in result


def test_strips_inline_code() -> None:
    result = clean_for_tts("Call `execute()` to start.")
    assert "`" not in result


def test_strips_h1_header() -> None:
    result = clean_for_tts("# Hagia Sophia\nBuilt in 537 AD.")
    assert "#" not in result
    assert "Hagia Sophia" in result


def test_strips_h3_header() -> None:
    result = clean_for_tts("### Opening Hours\nOpen daily 9am to 5pm.")
    assert "###" not in result
    assert "Opening Hours" in result


def test_strips_markdown_link_keeps_text() -> None:
    result = clean_for_tts("See [the cistern](https://example.com) nearby.")
    assert "the cistern" in result
    assert "https://" not in result
    assert "[" not in result
    assert "]" not in result


def test_strips_markdown_image() -> None:
    result = clean_for_tts("Here is ![Hagia Sophia](https://img.example.com/hs.jpg) from above.")
    assert "![" not in result
    assert "https://" not in result


def test_strips_combined_markdown_in_one_string() -> None:
    text = "## Top Picks\n- **Hagia Sophia** — *must see*\n- [Cistern](https://example.com)"
    result = clean_for_tts(text)
    assert "##" not in result
    assert "**" not in result
    assert "*" not in result
    assert "[" not in result
    assert "Hagia Sophia" in result
    assert "Cistern" in result


# ── Bullet point and numbered list conversion ─────────────────────────────────

def test_strips_dash_bullet_points() -> None:
    text = "Options:\n- First option\n- Second option\n- Third option"
    result = clean_for_tts(text)
    assert "- " not in result
    assert "First option" in result
    assert "Second option" in result


def test_strips_asterisk_bullet_points() -> None:
    text = "Places to visit:\n* Blue Mosque\n* Grand Bazaar"
    result = clean_for_tts(text)
    assert "* " not in result
    assert "Blue Mosque" in result


def test_strips_numbered_list() -> None:
    text = "Steps:\n1. Turn left\n2. Walk 200 metres\n3. Enter the gate"
    result = clean_for_tts(text)
    assert "1." not in result
    assert "2." not in result
    assert "Turn left" in result
    assert "Walk 200 metres" in result


# ── URL removal ───────────────────────────────────────────────────────────────

def test_removes_http_url() -> None:
    result = clean_for_tts("More info at http://example.com here.")
    assert "http://" not in result


def test_removes_https_url() -> None:
    result = clean_for_tts("Check https://maps.google.com/place/xyz for directions.")
    assert "https://" not in result


def test_removes_url_but_keeps_surrounding_text() -> None:
    result = clean_for_tts("Visit https://example.com for details.")
    assert "Visit" in result
    assert "for details" in result


# ── Abbreviation expansion ────────────────────────────────────────────────────

def test_expands_blvd() -> None:
    result = clean_for_tts("Walk down Istiklal Blvd.")
    assert "Blvd." not in result
    assert "Boulevard" in result


def test_expands_ave() -> None:
    result = clean_for_tts("Turn onto Cumhuriyet Ave.")
    assert "Ave." not in result
    assert "Avenue" in result


def test_expands_st() -> None:
    result = clean_for_tts("Head to Baker St. and turn right.")
    assert "St." not in result
    assert "Street" in result


def test_expands_min() -> None:
    result = clean_for_tts("It takes about 10 min. to walk there.")
    assert "min." not in result
    assert "minutes" in result


def test_expands_hr() -> None:
    result = clean_for_tts("The tour takes 2 hr. in total.")
    assert "hr." not in result
    assert "hours" in result


def test_expands_approx() -> None:
    result = clean_for_tts("It's approx. 500 metres away.")
    assert "approx." not in result
    assert "approximately" in result


def test_expands_vs() -> None:
    result = clean_for_tts("Old city vs. new city — both are worth seeing.")
    assert "vs." not in result
    assert "versus" in result


def test_expands_etc() -> None:
    result = clean_for_tts("You'll see mosques, bazaars, etc.")
    assert "etc." not in result
    assert "et cetera" in result


# ── Em dash replacement ───────────────────────────────────────────────────────

def test_replaces_em_dash_with_comma() -> None:
    result = clean_for_tts("Built in 537 AD — the largest dome at the time.")
    assert "—" not in result
    assert "," in result


def test_replaces_multiple_em_dashes() -> None:
    result = clean_for_tts("First — second — third.")
    assert "—" not in result


# ── Whitespace and newline collapse ───────────────────────────────────────────

def test_collapses_double_newline() -> None:
    result = clean_for_tts("First paragraph.\n\nSecond paragraph.")
    assert "\n" not in result
    assert "First paragraph" in result
    assert "Second paragraph" in result


def test_multi_paragraph_collapses_to_single_line() -> None:
    text = "Para one.\n\nPara two.\n\n\nPara three."
    result = clean_for_tts(text)
    assert "\n" not in result
    assert "Para one" in result
    assert "Para three" in result


def test_collapses_multiple_spaces() -> None:
    result = clean_for_tts("Too   many    spaces.")
    assert "  " not in result


# ── Terminal punctuation ──────────────────────────────────────────────────────

def test_adds_period_when_missing() -> None:
    result = clean_for_tts("No punctuation at the end")
    assert result.endswith(".")


def test_preserves_question_mark() -> None:
    result = clean_for_tts("Is it open on Sundays?")
    assert result.endswith("?")


def test_preserves_exclamation_mark() -> None:
    result = clean_for_tts("What a stunning view!")
    assert result.endswith("!")


# ── Clean text passthrough ────────────────────────────────────────────────────

def test_plain_text_passes_through_unchanged() -> None:
    plain = "The Hagia Sophia was built in 537 AD as a cathedral."
    assert clean_for_tts(plain) == plain


def test_empty_string_returns_empty() -> None:
    assert clean_for_tts("") == ""


# ── Complex / real-world inputs ───────────────────────────────────────────────

def test_realistic_informational_response() -> None:
    text = (
        "## Hagia Sophia\n\n"
        "Built in **537 AD**, it was the world's largest cathedral for nearly a thousand years. "
        "It's now a mosque — entry is free but [dress modestly](https://example.com).\n\n"
        "Opening hours: 9 min. before sunset."
    )
    result = clean_for_tts(text)
    assert "##" not in result
    assert "**" not in result
    assert "[" not in result
    assert "https://" not in result
    assert "\n" not in result
    assert "537 AD" in result
    assert "minutes" in result


def test_realistic_companion_response() -> None:
    text = (
        "You've walked approx. 6000 steps today — not bad! "
        "I'd suggest heading down Istiklal Blvd. toward Taksim. "
        "There's a great café there:\n\n- Strong coffee\n- Good wifi\n- No crowds"
    )
    result = clean_for_tts(text)
    assert "approx." not in result
    assert "approximately" in result
    assert "Blvd." not in result
    assert "Boulevard" in result
    assert "—" not in result
    assert "\n" not in result
    assert "- " not in result
