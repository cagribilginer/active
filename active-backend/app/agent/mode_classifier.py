from typing import Literal

from app.models.context_packet import ContextPacket

_FACTUAL_STARTERS = [
    "what is", "what's", "when does", "when is", "how far",
    "how much", "where is", "where's", "is it open", "is this",
]

_PERSONAL_SIGNALS = [
    "i feel", "i'm tired", "i'm hungry", "i love",
    "this is amazing", "i don't know", "any suggestions",
    "what should i", "recommend", "tell me about",
]


def classify_mode(packet: ContextPacket) -> Literal["informational", "companion"]:
    # Rule 1: AR tap with no text is always informational
    if packet.input.modality == "ar_tap" and len(packet.input.text.strip()) == 0:
        return "informational"

    # Rule 2: AR tap with a question is informational
    if packet.input.modality == "ar_tap" and len(packet.input.text.strip()) > 0:
        return "informational"

    # Rule 3: Auto-triggered (proactive) messages are companion
    if packet.input.modality == "auto":
        return "companion"

    # Rule 4: Short factual questions are informational
    text = packet.input.text.strip().lower()
    word_count = len(text.split())
    if word_count < 15 and any(text.startswith(s) for s in _FACTUAL_STARTERS):
        return "informational"

    # Rule 5: Emotional or personal language → companion
    if any(signal in text for signal in _PERSONAL_SIGNALS):
        return "companion"

    # Rule 6: Long conversation history + moderate message → companion
    history_len = len(packet.history) if packet.history else 0
    if history_len >= 4 and word_count > 10:
        return "companion"

    # Rule 7: Long message → leans companion
    if word_count > 25:
        return "companion"

    # Default: informational
    return "informational"
