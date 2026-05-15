"""
Tests for AgentRunner helpers.

clean_for_tts and extract_map_pins are pure functions — no mocks needed.
AgentRunner.run() integration is covered in test_routes.py (Prompt 12).
"""
import pytest

from app.agent.runner import (
    StreamingTextSegmenter,
    _build_user_message,
    clean_for_tts,
    clean_stream_segment,
    extract_map_pins,
    extract_tts_text,
    unwrap_json_reply,
)
from app.models.agent_response import MapPin  # noqa: F401
from app.models.context_packet import ContextPacket


# ── Helper ────────────────────────────────────────────────────────────────────

def _packet(modality: str, text: str = "", *, place_id: str | None = None,
            ar_tap_place_id: str | None = None) -> ContextPacket:
    payload: dict = {
        "user_id": "u",
        "session_id": "s",
        "request_id": "r",
        "timestamp": "2026-01-01T00:00:00Z",
        "input": {"modality": modality, "text": text},
        "location": {"latitude": 41.0, "longitude": 28.9},
        "physical": {"time_of_day": "14:00"},
    }
    if place_id is not None:
        payload["input"]["place_id"] = place_id
    if ar_tap_place_id is not None:
        payload["input"]["ar_tap"] = {"place_id": ar_tap_place_id}
    return ContextPacket.model_validate(payload)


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


# ── Length parity — tts_text must match reply_text length ────────────────────

def test_clean_for_tts_keeps_five_sentences() -> None:
    text = "Sentence one. Sentence two. Sentence three. Sentence four. Sentence five."
    result = clean_for_tts(text)
    # Phase B: no truncation — all five sentences must survive.
    assert "Sentence four" in result
    assert "Sentence five" in result


def test_clean_for_tts_does_not_cap_long_text() -> None:
    long = "A" * 150 + ". " + "B" * 150 + ". " + "C" * 150 + "."
    result = clean_for_tts(long)
    # Phase B: no character cap. Result should be close to the input length
    # (minor whitespace tweaks aside) and contain all three blocks.
    assert "A" * 150 in result
    assert "B" * 150 in result
    assert "C" * 150 in result


# ── extract_tts_text — Phase B: emotion tags + length parity ─────────────────


def test_extract_tts_text_strips_whitelisted_emotion_tag_from_reply() -> None:
    raw = "That's wild! [laughs] You should have seen the line."
    reply_text, _ = extract_tts_text(raw)
    assert "[laughs]" not in reply_text
    assert "That's wild!" in reply_text
    assert "You should have seen the line." in reply_text


def test_extract_tts_text_preserves_emotion_tag_in_tts_text() -> None:
    raw = "That's wild! [laughs] You should have seen the line."
    _, tts_text = extract_tts_text(raw)
    assert "[laughs]" in tts_text


def test_extract_tts_text_leaves_complex_brackets_alone() -> None:
    # Bracketed content with capitals/commas/spaces is NOT an emotion tag and
    # must survive in both reply and tts streams.
    raw = "Meet me at [Sultanahmet, Istanbul] tomorrow."
    reply_text, tts_text = extract_tts_text(raw)
    assert "[Sultanahmet, Istanbul]" in reply_text
    assert "[Sultanahmet, Istanbul]" in tts_text


def test_extract_tts_text_strips_non_whitelisted_bracket_from_tts() -> None:
    # Short lowercase bracket tokens that aren't whitelisted get stripped from
    # tts_text (Gemini would read them out literally). They remain in reply_text
    # because the LLM may have meant them as visible content.
    raw = "Hello [zaza] there."
    reply_text, tts_text = extract_tts_text(raw)
    assert "[zaza]" in reply_text
    assert "[zaza]" not in tts_text
    assert "Hello" in tts_text
    assert "there" in tts_text


def test_extract_tts_text_preserves_multiple_whitelisted_tags() -> None:
    raw = "What a day [sighs]. But honestly [laughs] I loved it."
    reply_text, tts_text = extract_tts_text(raw)
    assert "[sighs]" not in reply_text
    assert "[laughs]" not in reply_text
    assert "[sighs]" in tts_text
    assert "[laughs]" in tts_text


def test_clean_for_tts_preserves_whitelisted_emotion_tags() -> None:
    text = "That was unexpected [gasp]. I need a moment."
    result = clean_for_tts(text)
    assert "[gasp]" in result


# ── streaming segment cleaning ───────────────────────────────────────────────


def test_streaming_segmenter_waits_for_sentence_boundary() -> None:
    segmenter = StreamingTextSegmenter()

    assert segmenter.push("Hagia Sophia is just ahead") == []
    assert segmenter.push(", about five minutes away. ") == [
        "Hagia Sophia is just ahead, about five minutes away."
    ]


def test_streaming_segmenter_does_not_emit_partial_emotion_tag() -> None:
    segmenter = StreamingTextSegmenter()

    assert segmenter.push("That was wild [lau") == []
    assert segmenter.push("ghs]. Keep walking. ") == [
        "That was wild [laughs].",
        "Keep walking.",
    ]
    assert segmenter.flush() == []


def test_streaming_segmenter_keeps_emotion_tag_whole_under_any_delta_split() -> None:
    """Gemini 3.1 Flash renders `[laughs]` etc. as non-verbal audio cues only
    when the tag arrives in one synthesis call. The segmenter must never emit
    a segment that contains only part of a whitelisted tag, regardless of
    where the upstream stream splits the deltas."""
    full = "That was wild [laughs]. Keep walking past the fountain. "
    tag = "[laughs]"

    for split in range(1, len(full)):
        segmenter = StreamingTextSegmenter()
        emitted: list[str] = []
        emitted.extend(segmenter.push(full[:split]))
        emitted.extend(segmenter.push(full[split:]))
        emitted.extend(segmenter.flush())

        for segment in emitted:
            open_count = segment.count("[")
            close_count = segment.count("]")
            assert open_count == close_count, (
                f"unbalanced brackets in segment {segment!r} when delta split at {split}"
            )
            if "[" in segment or "]" in segment:
                assert tag in segment, (
                    f"segment {segment!r} contains a bracket fragment instead of "
                    f"the whole {tag} (delta split at {split})"
                )

        rejoined = "".join(emitted).replace(" ", "")
        assert rejoined == full.strip().replace(" ", ""), (
            f"lost content when delta split at {split}: {emitted!r}"
        )


def test_clean_stream_segment_strips_emotion_tag_from_reply_only() -> None:
    reply_text, tts_text = clean_stream_segment("That was wild [laughs].")

    assert "[laughs]" not in reply_text
    assert "[laughs]" in tts_text


def test_streaming_segmenter_flushes_final_fragment() -> None:
    segmenter = StreamingTextSegmenter()
    assert segmenter.push("Turn left at the fountain") == []
    assert segmenter.flush() == ["Turn left at the fountain"]


# ── _build_user_message — input.place_id surfacing ───────────────────────────


def test_build_user_message_text_without_place_id_returns_text() -> None:
    """Text turns without an input.place_id must round-trip the user's text
    untouched (no system-injected metadata)."""
    packet = _packet("text", text="What's good around here?")
    assert _build_user_message(packet) == "What's good around here?"


def test_build_user_message_text_with_input_place_id_appends_reference() -> None:
    """When the chat is opened from a POI thread, the Flutter client forwards
    place_id on InputData. The runner must surface it as a structured
    [USER REFERENCED PLACE] block so the LLM can ground its tool calls."""
    packet = _packet(
        "text",
        text="How long would it take to walk there?",
        place_id="ChIJabc1234",
    )
    msg = _build_user_message(packet)
    assert msg.startswith("How long would it take to walk there?")
    assert "[USER REFERENCED PLACE]" in msg
    assert "Google Place ID: ChIJabc1234" in msg


def test_build_user_message_voice_with_input_place_id_appends_reference() -> None:
    """Voice turns hit the same code path — STT-transcribed text plus the
    forwarded place_id from the originating POI sheet."""
    packet = _packet(
        "voice",
        text="Take me there.",
        place_id="ChIJxyz",
    )
    msg = _build_user_message(packet)
    assert "Take me there." in msg
    assert "Google Place ID: ChIJxyz" in msg


def test_build_user_message_text_with_blank_place_id_does_not_append() -> None:
    """An empty / whitespace-only place_id must be treated as absent — we
    never want to emit a "Google Place ID: " trailer with no value."""
    packet = _packet("text", text="hello", place_id="   ")
    assert _build_user_message(packet) == "hello"


def test_build_user_message_ar_tap_uses_ar_tap_place_id_not_input_place_id() -> None:
    """ar_tap turns must keep their existing wording (driven by ar_tap.place_id)
    and ignore input.place_id even if both are present."""
    packet = _packet(
        "ar_tap",
        text="when was this built?",
        ar_tap_place_id="ChIJ_AR",
        place_id="ChIJ_INPUT",
    )
    msg = _build_user_message(packet)
    assert "Place ID: ChIJ_AR" in msg
    # The runner should not double-mention the input.place_id under ar_tap.
    assert "[USER REFERENCED PLACE]" not in msg
    assert "ChIJ_INPUT" not in msg


def test_build_user_message_auto_modality_ignores_input_place_id() -> None:
    """auto/monitor turns are system-triggered — surfacing a referenced place
    here would confuse the proactive prompt."""
    packet = _packet("auto", text="periodic_check", place_id="ChIJsomething")
    msg = _build_user_message(packet)
    assert "[USER REFERENCED PLACE]" not in msg
    assert "System trigger:" in msg


def test_extract_tts_text_length_parity_for_plain_reply() -> None:
    # A plain reply with no markdown / URLs / emoji / tags must round-trip with
    # near-identical length in both reply_text and tts_text. Crucially, the
    # 300-char pre-Phase-B cap must NOT apply — the reply is longer than that.
    raw = (
        "Sultanahmet is the historic heart of Istanbul, with the Blue Mosque, "
        "Hagia Sophia, and Topkapi Palace all clustered within a short walk. "
        "If you have a couple of hours, start at the Hippodrome and work your "
        "way north — the route is mostly pedestrian and well signposted. "
        "Watch the cobblestones if you're tired; they get slick after rain."
    )
    reply_text, tts_text = extract_tts_text(raw)
    # Reply is ~340 chars; pre-Phase-B truncation would have capped tts at ~300.
    assert len(tts_text) > 320, f"tts_text was truncated: {len(tts_text)} chars"
    # The only mid-text differences are: em-dash → comma (same width). So the
    # two strings differ by at most a couple of trailing chars (terminal period
    # injection / whitespace strip).
    assert abs(len(reply_text) - len(tts_text)) <= 5
