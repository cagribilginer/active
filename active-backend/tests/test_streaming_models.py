import json

from app.models.streaming import AgentStreamEvent, sse_frame


def test_sse_frame_serializes_named_event_with_json_data() -> None:
    frame = sse_frame("segment", {"index": 1, "reply_text": "Hello"})

    assert frame.startswith("event: segment\n")
    assert frame.endswith("\n\n")
    data_line = frame.splitlines()[1]
    assert data_line.startswith("data: ")
    assert json.loads(data_line.removeprefix("data: ")) == {
        "index": 1,
        "reply_text": "Hello",
    }


def test_agent_stream_event_defaults_to_empty_data() -> None:
    event = AgentStreamEvent(event="done")

    assert event.event == "done"
    assert event.data == {}
