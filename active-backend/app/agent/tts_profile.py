"""Per-utterance TTS voice + tone derivation.

Maps `mode` + `ContextRulesTool` signals + (optional) user preference to a
`TtsProfile` carrying a Gemini speaker name and a natural-language
`performance_prompt`. The frontend (Flutter) passes the prompt to Gemini 3.1
Flash TTS prefixed to the spoken text, and the speaker into
`prebuiltVoiceConfig.voiceName`.

Pure, no I/O — safe to call from any node.
"""

from dataclasses import dataclass
from typing import Literal

Mode = Literal["informational", "companion", "monitor", "safety"]

DEFAULT_VOICE: str = "Callirrhoe"

# Base tone prompts per mode. Prefixed to the spoken text and read by Gemini
# 3.1 Flash TTS as a style directive — keep these brisk and matter-of-fact;
# avoid "warm / soft / gentle / unhurried / expressive" which the female
# default voice (Callirrhoe) interprets as breathy or theatrical.
_BASE_PROMPTS: dict[str, str] = {
    "companion": (
        "Speak at a natural, brisk conversational pace, like a friend chatting "
        "while walking. Direct and engaged — not theatrical, not breathy."
    ),
    "informational": (
        "Speak crisply at a natural conversational pace. Matter-of-fact and "
        "clear — no dramatic pauses, no slow enunciation."
    ),
    "monitor": (
        "Speak in a natural, neutral tone at a normal conversational pace. "
        "Just a quick observation — relaxed but not slow, friendly but not theatrical."
    ),
    "safety": (
        "Speak clearly and steadily at a natural pace. Calm, factual, direct — "
        "like a trusted friend stating the practical bits without drama."
    ),
}


@dataclass(frozen=True)
class TtsProfile:
    voice: str
    performance_prompt: str


def derive_tts_profile(
    mode: str,
    context_rules: dict | None,
    voice_override: str | None = None,
) -> TtsProfile:
    """Combine a per-mode base prompt with context modulation and resolve voice.

    Voice resolution: ``voice_override`` (if non-empty) wins; otherwise the
    project default (Callirrhoe). Caller is responsible for sourcing the
    override — Phase C nodes read it from the server-fetched
    ``UserProfileRow.voice``; pre-Phase C the packet's
    ``preferences.voice`` was used directly. The backend does not enforce a
    closed enum — the Flutter ``GeminiVoice.fromBackend`` parser tolerates
    unknown names and falls back client-side.
    """
    base = _BASE_PROMPTS.get(mode, _BASE_PROMPTS["companion"])
    modulation = _context_modulation(context_rules or {})
    prompt = base if not modulation else f"{base}{modulation}"

    voice = DEFAULT_VOICE
    if voice_override:
        candidate = voice_override.strip()
        if candidate:
            voice = candidate

    return TtsProfile(voice=voice, performance_prompt=prompt)


def _context_modulation(context_rules: dict) -> str:
    """Additive clauses appended to the base prompt based on situational signals.

    These tune empathy without dragging the pace — explicit "stay brisk" /
    "keep the pace natural" guards against the female default voice
    over-rotating into slow, breathy delivery on emotional cues.
    """
    parts: list[str] = []
    if context_rules.get("fatigue_level") == "high":
        parts.append(" The traveller is tired — sound caring but keep the pace brisk; don't drag.")
    if context_rules.get("time_period") == "night":
        parts.append(" It is late — slightly quieter, but keep the pace natural.")
    advisory = context_rules.get("weather_advisory")
    if advisory in {"stay_warm", "stay_dry"}:
        parts.append(" The weather is rough — sound grounded and practical, not dramatic.")
    return "".join(parts)
