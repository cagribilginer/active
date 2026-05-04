"""
Debug script: run a context packet through the pipeline and print
the system prompt + response without needing the full server.

Usage:
    python scripts/debug_input.py tests/dummy_packets/hey_text.json
    python scripts/debug_input.py '{"user_id": "u1", ...}'   # inline JSON
"""
import asyncio
import json
import sys
from pathlib import Path
from unittest.mock import AsyncMock, MagicMock

# Add project root to path
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from app.agent.graph import active_graph
from app.agent.prompts import build_context_dict, build_system_prompt
from app.models.context_packet import ContextPacket
from app.services.geocoding import reverse_geocode


async def debug_packet(packet_data: dict) -> None:
    packet = ContextPacket.model_validate(packet_data)

    # ── Step 1: Reverse geocode ──────────────────────────────────────────────
    print("\n── Reverse Geocoding ──")
    print(f"  Coords: ({packet.location.latitude}, {packet.location.longitude})")
    try:
        location_name = await reverse_geocode(packet.location.latitude, packet.location.longitude)
    except Exception as e:
        location_name = f"{packet.location.latitude}, {packet.location.longitude}"
        print(f"  FAILED: {e}")
    print(f"  Result: {location_name}")

    # ── Step 2: Build system prompt (no LLM call) ────────────────────────────
    print("\n── System Prompt (companion mode) ──")
    context = build_context_dict(packet, {}, location_name=location_name)
    prompt = build_system_prompt("companion", context)
    # Print just the context section
    for line in prompt.split("\n"):
        if line.strip().startswith("- User location:"):
            print(f"  {line.strip()}")
        elif line.strip().startswith("- Local time:"):
            print(f"  {line.strip()}")
        elif line.strip().startswith("- Weather:"):
            print(f"  {line.strip()}")
        elif line.strip().startswith("- Steps today:"):
            print(f"  {line.strip()}")

    # ── Step 3: Full graph invocation (requires env vars for Bedrock) ────────
    print("\n── Full Graph Invocation ──")
    try:
        from app.config import get_settings
        settings = get_settings()
        if not settings.AWS_ACCESS_KEY_ID:
            print("  SKIPPED: No AWS credentials configured.")
            print("  Set AWS_ACCESS_KEY_ID/AWS_SECRET_ACCESS_KEY in .env to run full pipeline.")
            return

        from app.services.bedrock_client import BedrockClient
        from app.services.memory_service import MemoryService
        from app.tools.context_rules import ContextRulesTool
        from app.tools.places import PlacesTool
        from app.tools.user_profile import UserProfileTool

        llm = BedrockClient()

        # Minimal tools
        context_rules_tool = ContextRulesTool()
        context_rules_output = await context_rules_tool.execute({
            "step_count": packet.physical.step_count,
            "time_of_day": packet.physical.time_of_day,
            "weather_condition": packet.physical.weather.condition if packet.physical.weather else None,
            "temperature_c": packet.physical.weather.temperature_c if packet.physical.weather else None,
            "latitude": packet.location.latitude,
            "longitude": packet.location.longitude,
        })

        tools = {context_rules_tool.name: context_rules_tool}

        memory_service = MagicMock()
        memory_service.retrieve_relevant_memories = AsyncMock(return_value=[])
        memory_service.store_session_memory = AsyncMock()

        print("  Running graph...")
        final_state = await active_graph.ainvoke({
            "packet": packet,
            "llm": llm,
            "tools": tools,
            "memory_service": memory_service,
            "context_rules_output": context_rules_output,
            "location_name": location_name,
            "mode": "",
            "memory_context": "none",
            "system_prompt": "",
            "tool_results": [],
            "reply_text": "",
            "tts_text": "",
            "map_pins": [],
        })

        print(f"\n── Result ──")
        print(f"  Mode: {final_state['mode']}")
        print(f"  Reply: {final_state['reply_text']}")
        print(f"  TTS: {final_state['tts_text'][:200]}...")
        print(f"  Map pins: {len(final_state['map_pins'])}")

    except ImportError as e:
        print(f"  SKIPPED (missing dep): {e}")
    except Exception as e:
        print(f"  ERROR: {e}")


def main() -> None:
    if len(sys.argv) < 2:
        print("Usage: python scripts/debug_input.py <packet.json or inline JSON>")
        sys.exit(1)

    arg = sys.argv[1]

    # Try as file path first
    path = Path(arg)
    if path.exists():
        with open(path) as f:
            data = json.load(f)
    else:
        # Try as inline JSON
        try:
            data = json.loads(arg)
        except json.JSONDecodeError:
            print(f"ERROR: '{arg}' is neither a valid file path nor valid JSON")
            sys.exit(1)

    print(f"── Input ──")
    print(f"  Text: {data.get('input', {}).get('text', '(none)')!r}")
    print(f"  Location: ({data['location']['latitude']}, {data['location']['longitude']})")

    asyncio.run(debug_packet(data))


if __name__ == "__main__":
    main()
