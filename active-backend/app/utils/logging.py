"""
Structured JSON logging for the A.C.T.I.V.E. backend.

Every log line is a JSON object with at minimum:
  timestamp, level, tag, message

When a request context has been set (via set_log_context / set_log_duration),
the following fields are also included:
  request_id, user_id, endpoint, duration_ms

Semantic tags ([ROUTER], [MONITOR], etc.) remain inside the message field per
CLAUDE.md convention.  Do NOT log Authorization headers or full request bodies.
"""
import json
import logging
import sys
from contextvars import ContextVar

# Per-request context — isolated per async task automatically
_ctx_request_id: ContextVar[str] = ContextVar("request_id", default="")
_ctx_user_id: ContextVar[str] = ContextVar("user_id", default="")
_ctx_endpoint: ContextVar[str] = ContextVar("endpoint", default="")
_ctx_duration_ms: ContextVar[int] = ContextVar("duration_ms", default=0)


def set_log_context(
    *,
    request_id: str = "",
    user_id: str = "",
    endpoint: str = "",
) -> None:
    _ctx_request_id.set(request_id)
    _ctx_user_id.set(user_id)
    _ctx_endpoint.set(endpoint)
    _ctx_duration_ms.set(0)


def set_log_duration(duration_ms: int) -> None:
    _ctx_duration_ms.set(duration_ms)


class _ContextFilter(logging.Filter):
    def filter(self, record: logging.LogRecord) -> bool:
        record.ctx_request_id = _ctx_request_id.get()  # type: ignore[attr-defined]
        record.ctx_user_id = _ctx_user_id.get()  # type: ignore[attr-defined]
        record.ctx_endpoint = _ctx_endpoint.get()  # type: ignore[attr-defined]
        record.ctx_duration_ms = _ctx_duration_ms.get()  # type: ignore[attr-defined]
        return True


class _JSONFormatter(logging.Formatter):
    def format(self, record: logging.LogRecord) -> str:
        data: dict = {
            "timestamp": self.formatTime(record, "%Y-%m-%dT%H:%M:%S"),
            "level": record.levelname,
            "tag": record.name,
            "message": record.getMessage(),
        }
        request_id = getattr(record, "ctx_request_id", "")
        if request_id:
            data["request_id"] = request_id
        user_id = getattr(record, "ctx_user_id", "")
        if user_id:
            data["user_id"] = user_id
        endpoint = getattr(record, "ctx_endpoint", "")
        if endpoint:
            data["endpoint"] = endpoint
        duration_ms = getattr(record, "ctx_duration_ms", 0)
        if duration_ms:
            data["duration_ms"] = duration_ms
        if record.exc_info:
            data["exc_info"] = self.formatException(record.exc_info)
        return json.dumps(data)


def get_logger(tag: str) -> logging.Logger:
    logger = logging.getLogger(tag)
    if not logger.handlers:
        handler = logging.StreamHandler(sys.stdout)
        handler.addFilter(_ContextFilter())
        handler.setFormatter(_JSONFormatter())
        logger.addHandler(handler)
        logger.setLevel(logging.INFO)
        logger.propagate = False
    return logger


API = get_logger("[API]")
AGENT = get_logger("[AGENT]")
TOOLS = get_logger("[TOOLS]")
CACHE = get_logger("[CACHE]")
DB = get_logger("[DB]")
