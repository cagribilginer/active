import json
import re
import uuid
from datetime import datetime, timezone

from app.models.agent_response import AgentResponse, MapPin
from app.models.context_packet import ContextPacket
from app.services.bedrock_client import BedrockClient
from app.tools.base import Tool
from app.utils import logging as log

# Abbreviation expansions for TTS
_ABBREVIATIONS: list[tuple[str, str]] = [
    (r"\bBlvd\.", "Boulevard"),
    (r"\bAve\.", "Avenue"),
    (r"\bSt\.", "Street"),
    (r"\bDr\.", "Drive"),
    (r"\bmin\.", "minutes"),
    (r"\bhr\.", "hours"),
    (r"\bapprox\.", "approximately"),
    (r"\bvs\.", "versus"),
    (r"\betc\.", "et cetera"),
]

_FILLER_PHRASES: list[str] = [
    r"It's worth noting that\s*",
    r"It is worth noting that\s*",
    r"Interestingly,?\s*",
    r"As a matter of fact,?\s*",
    r"In fact,?\s*",
    r"Actually,?\s*",
    r"To be honest,?\s*",
    r"I should mention that\s*",
    r"It's important to note that\s*",
    r"You might find it interesting that\s*",
    r"Just so you know,?\s*",
    r"Fun fact:?\s*",
    r"By the way,?\s*",
]

_PRACTICAL_PAREN_RE = re.compile(
    r"\b(closed|open|free|entry|fee|price|cash|card|accessible)\b", re.IGNORECASE
)

_EMOJI_RE = re.compile(
    r"[\U0001F600-\U0001F64F"
    r"\U0001F300-\U0001F5FF"
    r"\U0001F680-\U0001F6FF"
    r"\U0001F1E0-\U0001F1FF"
    r"\U00002702-\U000027B0"
    r"\U0001FA00-\U0001FA6F"
    r"\U0001FA70-\U0001FAFF"
    r"\U00002600-\U000026FF"
    r"]+",
)

# Gemini-documented audio cue tags
# (https://ai.google.dev/gemini-api/docs/speech-generation#audio-tags).
# The LLM may embed these inline in its reply. They survive into tts_text
# (Gemini renders them as non-verbal sounds) but are stripped from reply_text
# so the chat bubble shows clean prose.
EMOTION_TAGS: frozenset[str] = frozenset({
    "amazed", "crying", "curious", "excited", "sighs", "gasp",
    "giggles", "laughs", "mischievously", "panicked", "sarcastic",
    "serious", "shouting", "tired", "trembling", "whispers",
})

# Matches a short lowercase bracket token like [laughs]. Deliberately narrow
# so place-name brackets ([Sultanahmet, Istanbul]) and price brackets
# ([50 TL]) survive — capitals, commas, digits, and spaces are not in the
# character class.
_BRACKET_TAG_RE = re.compile(r"\[([a-z_]{1,20})\]", re.IGNORECASE)


class AgentRunner:
    def __init__(self, llm_client: BedrockClient, tools: dict[str, Tool]) -> None:
        self._llm = llm_client
        self._tools = tools

    async def run(
        self,
        packet: ContextPacket,
        mode: str,
        system_prompt: str,
    ) -> tuple[AgentResponse, list[dict]]:
        from app.agent.prompts import build_conversation_history

        history = build_conversation_history(packet)
        user_message = _build_user_message(packet)

        # Track tool results during this request for map-pin extraction
        tool_results: list[dict] = []

        async def tool_executor(tool_name: str, args: dict) -> dict:
            log.AGENT.info(f"Tool call: {tool_name} args={args}")
            if tool_name not in self._tools:
                return {"error": f"unknown tool: {tool_name}"}
            try:
                result = await self._tools[tool_name].execute(args)
                tool_results.append({"tool": tool_name, "args": args, "result": result})
                return result
            except Exception as exc:
                error = {"error": f"{tool_name} failed: {exc}"}
                tool_results.append({"tool": tool_name, "args": args, "result": error})
                return error

        raw_reply = await self._llm.generate_with_tool_loop(
            system_prompt=system_prompt,
            user_message=user_message,
            history=history,
            tool_executor=tool_executor,
        )
        raw_reply = unwrap_json_reply(raw_reply)

        reply_text, tts_text = extract_tts_text(raw_reply)
        map_pins = extract_map_pins(reply_text, tool_results)

        agent_response = AgentResponse(
            request_id=packet.request_id,
            mode=mode,  # type: ignore[arg-type]
            reply_text=reply_text,
            tts_text=tts_text,
            map_pins=map_pins,
            processing_time_ms=0,  # caller fills this in
            timestamp=datetime.now(timezone.utc).isoformat(),
        )
        return agent_response, tool_results


# ── JSON unwrap safety net ────────────────────────────────────────────────────

def unwrap_json_reply(text: str) -> str:
    """If the LLM accidentally wraps its reply in JSON, extract the text value."""
    stripped = text.strip()
    if not stripped.startswith("{"):
        return text
    try:
        parsed = json.loads(stripped)
        if not isinstance(parsed, dict):
            return text
        for key in ("reply_text", "reply", "text", "response", "message", "tts_text"):
            if key in parsed and isinstance(parsed[key], str):
                return parsed[key]
        return text
    except (json.JSONDecodeError, ValueError):
        return text


# ── User message builder ──────────────────────────────────────────────────────

def _build_user_message(packet: ContextPacket) -> str:
    modality = packet.input.modality
    text = packet.input.text.strip()
    place_id = packet.input.ar_tap.place_id if packet.input.ar_tap else ""

    if modality == "ar_tap" and not text:
        return f"The user tapped on a building in AR. Place ID: {place_id}. Tell them about this place."
    if modality == "ar_tap" and text:
        return f"The user tapped on a building in AR (Place ID: {place_id}) and asked: {text}"
    if modality == "auto":
        return f"System trigger: {text}. Generate a proactive message for the user."

    # text / voice — when the chat was opened from a POI thread, the client
    # forwards the Google place_id on input.place_id. Surface it as a
    # structured reference so the agent's tool calls (get_place_details,
    # get_route_summary) can ground on a specific place rather than parsing
    # it out of the prose.
    input_place_id = (packet.input.place_id or "").strip()
    if input_place_id:
        return f"{text}\n\n[USER REFERENCED PLACE]\nGoogle Place ID: {input_place_id}"
    return text


# ── TTS extractor + cleaner ───────────────────────────────────────────────────


def extract_tts_text(raw_reply: str) -> tuple[str, str]:
    """Split an LLM reply into ``(reply_text, tts_text)``.

    Both halves are derived from the same source — there is no length or
    content divergence. The only differences are:

    * ``reply_text`` strips whitelisted Gemini emotion tags (``[laughs]``,
      ``[sighs]``, ...) so the chat bubble shows clean prose.
    * ``tts_text`` strips markdown / URLs / emoji / filler / non-whitelisted
      brackets, but preserves whitelisted emotion tags so Gemini renders them
      as audio cues.
    """
    raw = raw_reply.strip()
    return _strip_emotion_tags(raw), clean_for_tts(raw)


class StreamingTextSegmenter:
    """Buffers LLM text deltas until they are safe to clean and speak.

    Token-level cleaning is unsafe for TTS because markdown, URLs, parentheses,
    and Gemini emotion tags may arrive across multiple deltas. This segmenter
    commits only stable sentence/phrase units and leaves the final fragment for
    [flush].
    """

    def __init__(self, *, min_clause_chars: int = 90, max_buffer_chars: int = 220) -> None:
        self._buffer = ""
        self._min_clause_chars = min_clause_chars
        self._max_buffer_chars = max_buffer_chars

    def push(self, delta: str) -> list[str]:
        if not delta:
            return []
        self._buffer += delta
        return self._drain(final=False)

    def flush(self) -> list[str]:
        return self._drain(final=True)

    def _drain(self, *, final: bool) -> list[str]:
        segments: list[str] = []
        while True:
            boundary = self._find_boundary(final=final)
            if boundary is None:
                break
            segment = self._buffer[:boundary].strip()
            self._buffer = self._buffer[boundary:].lstrip()
            if segment:
                segments.append(segment)
        return segments

    def _find_boundary(self, *, final: bool) -> int | None:
        if not self._buffer.strip():
            if final:
                self._buffer = ""
            return None

        if self._has_open_bracket():
            return None

        if final:
            return len(self._buffer)

        for match in re.finditer(r"[.!?](?:[\"')\]]+)?(?:\s+|$)", self._buffer):
            return match.end()

        # Long comma/semicolon clauses are useful for low-latency speech, but
        # avoid very short fragments because they sound choppy in Gemini TTS.
        if len(self._buffer) >= self._min_clause_chars:
            for match in re.finditer(r"[,;:](?:\s+|$)", self._buffer):
                if match.end() >= self._min_clause_chars:
                    return match.end()

        if len(self._buffer) >= self._max_buffer_chars:
            last_space = self._buffer.rfind(" ", 0, self._max_buffer_chars)
            if last_space > self._min_clause_chars:
                return last_space + 1
            return self._max_buffer_chars

        return None

    def _has_open_bracket(self) -> bool:
        return self._buffer.rfind("[") > self._buffer.rfind("]")


def clean_stream_segment(segment: str) -> tuple[str, str]:
    """Clean a committed streamed segment for chat display and TTS."""

    return extract_tts_text(segment)


def _strip_emotion_tags(text: str) -> str:
    """Remove whitelisted Gemini emotion tags from text (used for reply_text)."""
    def repl(m: re.Match[str]) -> str:
        return "" if m.group(1).lower() in EMOTION_TAGS else m.group(0)
    cleaned = _BRACKET_TAG_RE.sub(repl, text)
    # Collapse double-spaces left behind where a tag was removed mid-sentence.
    cleaned = re.sub(r" {2,}", " ", cleaned)
    # Tighten spacing around punctuation: "wild! [laughs] Anyway" → "wild! Anyway"
    cleaned = re.sub(r" +([.,!?;:])", r"\1", cleaned)
    return cleaned.strip()


def _strip_unknown_brackets(text: str) -> str:
    """Remove non-whitelisted bracket tokens (used inside ``clean_for_tts``).

    Gemini reads unrecognized short bracket tokens like ``[grins]`` literally,
    which is jarring. We keep whitelisted tags so the audio cue still fires.
    """
    def repl(m: re.Match[str]) -> str:
        return m.group(0) if m.group(1).lower() in EMOTION_TAGS else ""
    return _BRACKET_TAG_RE.sub(repl, text)


def clean_for_tts(text: str) -> str:
    """Strip markdown, filler, and emoji so the text is suitable for TTS.

    The output preserves whitelisted Gemini emotion tags (e.g. ``[laughs]``)
    so the synthesizer can render them as non-verbal audio cues. No length
    truncation — tts_text matches reply_text in length up to the cleaning
    differences (markdown, URLs, emoji).
    """
    # Remove markdown images
    text = re.sub(r"!\[.*?\]\(.*?\)", "", text)
    # Remove markdown links — keep the display text. This regex requires
    # `(url)` after the brackets, so bare emotion tags like `[laughs]` are
    # not affected.
    text = re.sub(r"\[([^\]]+)\]\([^\)]+\)", r"\1", text)
    # Remove bold and italic (**text**, *text*, __text__, _text_)
    text = re.sub(r"\*{1,2}([^*]+)\*{1,2}", r"\1", text)
    text = re.sub(r"_{1,2}([^_]+)_{1,2}", r"\1", text)
    # Remove inline code
    text = re.sub(r"`[^`]+`", "", text)
    # Remove markdown headers (## Heading)
    text = re.sub(r"^#{1,6}\s+", "", text, flags=re.MULTILINE)
    # Remove bare URLs
    text = re.sub(r"https?://\S+", "", text)
    # Convert bullet points and numbered list items to flowing text
    text = re.sub(r"^\s*[-*•]\s+", "", text, flags=re.MULTILINE)
    text = re.sub(r"^\s*\d+\.\s+", "", text, flags=re.MULTILINE)
    # Replace em dashes with commas for natural pausing
    text = re.sub(r"\s*—\s*", ", ", text)
    # Remove non-practical parenthetical asides
    def _keep_paren(m: re.Match) -> str:  # type: ignore[type-arg]
        return m.group(0) if _PRACTICAL_PAREN_RE.search(m.group(0)) else ""
    text = re.sub(r"\s*\([^)]{0,80}\)", _keep_paren, text)
    # Strip filler phrases
    for filler in _FILLER_PHRASES:
        text = re.sub(filler, "", text, flags=re.IGNORECASE)
    # Expand abbreviations
    for pattern, replacement in _ABBREVIATIONS:
        text = re.sub(pattern, replacement, text)
    # Drop non-whitelisted short bracket tokens so Gemini doesn't read them out.
    text = _strip_unknown_brackets(text)
    return _finalize_tts_text(text)


def _finalize_tts_text(text: str) -> str:
    """Emoji strip + whitespace collapse + terminal-punctuation. No length cap."""
    text = _EMOJI_RE.sub("", text)
    text = re.sub(r"\n+", " ", text)
    text = re.sub(r" {2,}", " ", text)
    text = text.strip()
    if not text:
        return ""
    if text[-1] not in (".", "!", "?"):
        text += "."
    return text


# ── Map pin extractor ─────────────────────────────────────────────────────────

def extract_map_pins(response_text: str, tool_results: list[dict]) -> list[MapPin]:
    """Build map pins from any Places tool results fetched during this request."""
    pins: list[MapPin] = []
    seen_ids: set[str] = set()

    def _add(place_id: str, name: str | None, latitude: float | None, longitude: float | None) -> None:
        if not place_id or place_id in seen_ids:
            return
        seen_ids.add(place_id)
        pins.append(
            MapPin(
                place_id=place_id,
                label=name or place_id,
                latitude=latitude,
                longitude=longitude,
            )
        )

    for entry in tool_results:
        tool_name = entry.get("tool")
        result = entry.get("result", {})
        if not isinstance(result, dict) or "error" in result:
            continue

        if tool_name == "get_place_details":
            place_id: str = entry.get("args", {}).get("place_id", "")
            _add(
                place_id,
                result.get("name"),
                result.get("latitude"),
                result.get("longitude"),
            )
        elif tool_name == "search_nearby_places":
            # Surface the raw shortlist so the mobile client can render markers
            # for everything the agent considered. Agents drill into top 1-3
            # via get_place_details, already captured above.
            for hit in result.get("results", []):
                _add(
                    hit.get("place_id", ""),
                    hit.get("name"),
                    hit.get("latitude"),
                    hit.get("longitude"),
                )

    return pins
