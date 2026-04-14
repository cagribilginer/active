"""List Gemini model names that support generateContent (uses GEMINI_API_KEY from .env or env)."""
import os
import sys
from pathlib import Path

from google import genai


def _load_gemini_api_key() -> str:
    env_path = Path(__file__).resolve().parent.parent / ".env"
    if env_path.exists():
        for line in env_path.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if line.startswith("GEMINI_API_KEY=") and not line.startswith("#"):
                return line.split("=", 1)[1].strip().strip('"').strip("'")
    return os.environ.get("GEMINI_API_KEY", "")


def main() -> None:
    api_key = _load_gemini_api_key()
    if not api_key:
        print("Set GEMINI_API_KEY in .env or the environment.", file=sys.stderr)
        sys.exit(1)

    client = genai.Client(api_key=api_key)
    for model in client.models.list():
        actions = getattr(model, "supported_actions", None) or []
        if "generateContent" in actions:
            print(model.name)


if __name__ == "__main__":
    main()
