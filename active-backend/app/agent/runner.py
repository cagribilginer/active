import re
import uuid
from datetime import datetime, timezone

from app.models.agent_response import AgentResponse, ArOverlay
from app.models.context_packet import ContextPacket
from app.services.gemini_client import GeminiClient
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


class AgentRunner:
    def __init__(self, gemini_client: GeminiClient, tools: dict[str, Tool]) -> None:
        self._gemini = gemini_client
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

        # Track tool results during this request for AR overlay extraction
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

        reply_text = await self._gemini.generate_with_tool_loop(
            system_prompt=system_prompt,
            user_message=user_message,
            history=history,
            tool_executor=tool_executor,
        )

        tts_text = clean_for_tts(reply_text)
        ar_overlays = extract_ar_overlays(reply_text, tool_results)

        agent_response = AgentResponse(
            request_id=packet.request_id,
            mode=mode,  # type: ignore[arg-type]
            reply_text=reply_text,
            tts_text=tts_text,
            ar_overlays=ar_overlays,
            processing_time_ms=0,  # caller fills this in
            timestamp=datetime.now(timezone.utc).isoformat(),
        )
        return agent_response, tool_results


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


# ── TTS cleaner ───────────────────────────────────────────────────────────────

def clean_for_tts(text: str) -> str:
    """Strip markdown and formatting so the text sounds natural when spoken."""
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
    # Expand abbreviations
    for pattern, replacement in _ABBREVIATIONS:
        text = re.sub(pattern, replacement, text)
    # Collapse multiple newlines to a single space
    text = re.sub(r"\n+", " ", text)
    # Collapse multiple spaces
    text = re.sub(r" {2,}", " ", text)
    # Strip leading/trailing whitespace
    text = text.strip()
    # Ensure text ends with proper punctuation
    if text and text[-1] not in (".", "!", "?"):
        text += "."
    return text


# ── AR overlay extractor ──────────────────────────────────────────────────────

def extract_ar_overlays(response_text: str, tool_results: list[dict]) -> list[ArOverlay]:
    """Build AR overlays from any Places tool results fetched during this request."""
    overlays: list[ArOverlay] = []
    seen_ids: set[str] = set()

    for entry in tool_results:
        if entry.get("tool") != "get_place_details":
            continue
        result = entry.get("result", {})
        if "error" in result:
            continue

        place_id: str = entry.get("args", {}).get("place_id", "")
        if not place_id or place_id in seen_ids:
            continue

        seen_ids.add(place_id)
        overlays.append(
            ArOverlay(
                place_id=place_id,
                label=result.get("name") or place_id,
                latitude=result.get("latitude"),
                longitude=result.get("longitude"),
            )
        )

    return overlays
