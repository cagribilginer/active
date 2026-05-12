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

_MAX_TTS_SENTENCES = 3
_MAX_TTS_CHARS = 300

# Matches a <tts>...</tts> block (case-insensitive, DOTALL — spans newlines).
_TTS_TAG_RE = re.compile(r"<tts>\s*(.*?)\s*</tts>", re.IGNORECASE | re.DOTALL)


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
    return text


# ── TTS extractor + cleaner ───────────────────────────────────────────────────


def extract_tts_text(raw_reply: str) -> tuple[str, str]:
    """Pull a `<tts>...</tts>` block out of an LLM reply.

    Returns ``(reply_text_without_tag, tts_text)``. When the LLM emits the
    block we use its content verbatim (after a light finalize pass for length
    and punctuation safety). When the block is missing we fall back to
    ``clean_for_tts(reply_text)`` so the surface contract holds even if the
    model ignores the instruction.

    Bracketed emotion markers like ``[laughs]`` inside the block are preserved
    — `_finalize_tts_text` only strips emoji and trims whitespace/length, it
    does not touch square brackets.
    """
    match = _TTS_TAG_RE.search(raw_reply)
    if match:
        spoken_raw = match.group(1)
        # Strip the tag from the visible reply.
        visible = (raw_reply[: match.start()] + raw_reply[match.end():]).strip()
        return visible, _finalize_tts_text(spoken_raw)
    cleaned = raw_reply.strip()
    return cleaned, clean_for_tts(cleaned)


def clean_for_tts(text: str) -> str:
    """Strip markdown, filler, and excess length so the text is concise for TTS.

    Used as the fallback when the LLM does not provide a ``<tts>`` block.
    """
    # Remove markdown images
    text = re.sub(r"!\[.*?\]\(.*?\)", "", text)
    # Remove markdown links — keep the display text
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
    return _finalize_tts_text(text)


def _finalize_tts_text(text: str) -> str:
    """Common tail: emoji + whitespace + terminal-punctuation + length caps."""
    text = _EMOJI_RE.sub("", text)
    text = re.sub(r"\n+", " ", text)
    text = re.sub(r" {2,}", " ", text)
    text = text.strip()
    if not text:
        return ""
    if text[-1] not in (".", "!", "?"):
        text += "."
    sentences = re.split(r"(?<=[.!?])\s+", text)
    if len(sentences) > _MAX_TTS_SENTENCES:
        text = " ".join(sentences[:_MAX_TTS_SENTENCES])
        if text and text[-1] not in (".", "!", "?"):
            text += "."
    if len(text) > _MAX_TTS_CHARS:
        truncated = text[:_MAX_TTS_CHARS]
        last_end = max(truncated.rfind("."), truncated.rfind("!"), truncated.rfind("?"))
        if last_end > 0:
            text = truncated[: last_end + 1]
        else:
            text = truncated.rstrip() + "."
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
