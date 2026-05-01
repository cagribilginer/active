from pathlib import Path

_PROMPT_FILE = Path(__file__).parent / "safety_reasoning.txt"


def load_safety_reasoning_prompt() -> str:
    """Load safety reasoning system prompt from file."""
    return _PROMPT_FILE.read_text(encoding="utf-8")
