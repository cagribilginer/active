from typing import Literal

from app.models.context_packet import ContextPacket

_FACTUAL_STARTERS = [
    "what is", "what's", "when does", "when is", "how far",
    "how much", "where is", "where's", "is it open", "is this",
]

_SAFETY_KEYWORDS = [
    "safe", "safety", "dangerous", "danger", "crime",
    "sketchy", "dodgy", "shady", "walk alone", "walking alone",
    "is it safe", "risk", "risky", "night walk", "unsafe",
    "mugged", "theft", "pickpocket",
    "safest route", "safest way", "safe route", "safe way to walk",
    "safe to walk to", "walk safely", "safe path",
]

_RECOMMENDATION_KEYWORDS = [
    "find", "suggest", "where should", "what's good",
    "looking for", "nearby", "around here", "recommend",
    "any suggestions", "what should i",
]

_PERSONAL_SIGNALS = [
    "i feel", "i'm tired", "i'm hungry", "i love",
    "this is amazing", "i don't know",
    "tell me about",
]


def classify_mode(packet: ContextPacket) -> Literal["informational", "companion", "monitor", "safety"]:
    # Rule 1: AR tap → always informational
    if packet.input.modality == "ar_tap":
        return "informational"

    # Rule 2: Auto-triggered (proactive) → monitor
    if packet.input.modality == "auto":
        return "monitor"

    text = packet.input.text.strip().lower()
    word_count = len(text.split())

    # Toggle: when the user opted out of safety routing, never route to the
    # SafetyNode. Safety-flavored questions are answered conversationally by
    # CompanionAgent without scored routes or risk lectures.
    safety_routing_enabled = (
        packet.preferences is None or packet.preferences.safety_routing
    )

    # Rule 3: Safety-related keywords → safety (only if user opted in)
    if safety_routing_enabled and any(kw in text for kw in _SAFETY_KEYWORDS):
        return "safety"

    # Rule 4: Recommendation/suggestion keywords → companion
    if any(kw in text for kw in _RECOMMENDATION_KEYWORDS):
        return "companion"

    # Rule 4: Short factual questions about a specific place → informational
    if word_count < 15 and any(text.startswith(s) for s in _FACTUAL_STARTERS):
        return "informational"

    # Rule 5: Emotional or personal language → companion
    if any(signal in text for signal in _PERSONAL_SIGNALS):
        return "companion"

    # Rule 6: Long conversation history + moderate message → companion
    history_len = len(packet.history) if packet.history else 0
    if history_len >= 4 and word_count > 10:
        return "companion"

    # Rule 7: Long message → companion
    if word_count > 25:
        return "companion"

    # Default: companion (matches supervisor behavior)
    return "companion"
