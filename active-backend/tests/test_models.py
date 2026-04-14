import json
from pathlib import Path

import pytest
from pydantic import ValidationError

from app.models.agent_response import AgentResponse, ArOverlay
from app.models.context_packet import ContextPacket

PACKETS_DIR = Path(__file__).parent / "dummy_packets"


def load_packet(filename: str) -> dict:
    with open(PACKETS_DIR / filename) as f:
        return json.load(f)


def test_parse_ar_tap_packet() -> None:
    data = load_packet("istanbul_hagia_sophia.json")
    packet = ContextPacket.model_validate(data)

    assert packet.user_id == "usr_mert_42"
    assert packet.input.modality == "ar_tap"
    assert packet.input.ar_tap is not None
    assert packet.input.ar_tap.place_id == "ChIJy5JKYE65yhQRbNhkMtBBv2M"
    assert isinstance(packet.location.latitude, float)
    assert isinstance(packet.location.longitude, float)


def test_parse_voice_packet() -> None:
    data = load_packet("istanbul_voice_tired.json")
    packet = ContextPacket.model_validate(data)

    assert packet.input.modality == "voice"
    assert "tired" in packet.input.text
    assert packet.physical.step_count is not None
    assert packet.physical.step_count > 9000


def test_invalid_time_format() -> None:
    data = load_packet("istanbul_hagia_sophia.json")
    data["physical"]["time_of_day"] = "3pm"

    with pytest.raises(ValidationError):
        ContextPacket.model_validate(data)


def test_extra_fields_ignored() -> None:
    data = load_packet("istanbul_hagia_sophia.json")
    data["foo"] = "bar"
    data["unknown_future_field"] = {"nested": True}

    packet = ContextPacket.model_validate(data)
    assert packet.user_id == "usr_mert_42"


def test_agent_response_serialization() -> None:
    response = AgentResponse(
        request_id="req_test_001",
        mode="informational",
        reply_text="The Hagia Sophia was built in **537 AD**.",
        tts_text="The Hagia Sophia was built in 537 AD.",
        ar_overlays=[
            ArOverlay(
                place_id="ChIJy5JKYE65yhQRbNhkMtBBv2M",
                label="Hagia Sophia",
                latitude=41.0086,
                longitude=28.9802,
            )
        ],
        processing_time_ms=342,
        timestamp="2026-04-12T15:32:10Z",
    )

    json_str = response.model_dump_json()
    restored = AgentResponse.model_validate_json(json_str)

    assert restored.request_id == response.request_id
    assert restored.mode == response.mode
    assert restored.reply_text == response.reply_text
    assert restored.tts_text == response.tts_text
    assert len(restored.ar_overlays) == 1
    assert restored.ar_overlays[0].place_id == "ChIJy5JKYE65yhQRbNhkMtBBv2M"
    assert restored.processing_time_ms == 342
