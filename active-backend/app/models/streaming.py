import json
from typing import Any, Literal

from pydantic import BaseModel, Field


StreamEventName = Literal[
    "start",
    "thinking",
    "using_tool",
    "segment",
    "metadata",
    "suppress",
    "error",
    "done",
]


class AgentStreamEvent(BaseModel):
    """Typed Server-Sent Event payload for `/v1/process/stream`.

    The outer SSE `event:` field mirrors [event], while [data] is encoded as
    JSON. Keeping all event data object-shaped makes the Flutter parser simple
    and leaves room for additive fields without changing the framing.
    """

    event: StreamEventName
    data: dict[str, Any] = Field(default_factory=dict)


def sse_frame(event: StreamEventName, data: dict[str, Any] | None = None) -> str:
    """Encode one SSE frame.

    Uses compact JSON so mobile parsing is predictable and payloads stay small.
    Newlines inside JSON strings are legal because JSON escapes them.
    """

    payload = json.dumps(data or {}, ensure_ascii=False, separators=(",", ":"))
    return f"event: {event}\ndata: {payload}\n\n"
