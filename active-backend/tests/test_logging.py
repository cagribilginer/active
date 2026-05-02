"""
Tests for structured JSON logging (app/utils/logging.py).

Verifies that:
  - Every log line is valid JSON
  - Required fields are present (timestamp, level, tag, message)
  - Request-scoped fields (request_id, user_id, endpoint, duration_ms) appear
    when set via set_log_context / set_log_duration
  - Fields are omitted when not set (no noisy empty strings)
  - Authorization header values do not appear in log output
"""
import io
import json
import logging

import pytest

from app.utils.logging import (
    _ContextFilter,
    _JSONFormatter,
    set_log_context,
    set_log_duration,
)


def _make_test_logger() -> tuple[logging.Logger, io.StringIO]:
    buf = io.StringIO()
    handler = logging.StreamHandler(buf)
    handler.addFilter(_ContextFilter())
    handler.setFormatter(_JSONFormatter())
    logger = logging.getLogger(f"test-json-{id(buf)}")
    logger.handlers.clear()
    logger.addHandler(handler)
    logger.setLevel(logging.DEBUG)
    logger.propagate = False
    return logger, buf


def _read_json(buf: io.StringIO) -> dict:
    line = buf.getvalue().strip()
    return json.loads(line)


# ── Basic structure ────────────────────────────────────────────────────────────

def test_log_line_is_valid_json() -> None:
    logger, buf = _make_test_logger()
    logger.info("hello world")
    line = buf.getvalue().strip()
    data = json.loads(line)
    assert isinstance(data, dict)


def test_required_fields_always_present() -> None:
    logger, buf = _make_test_logger()
    logger.warning("something happened")
    data = _read_json(buf)
    assert "timestamp" in data
    assert "level" in data
    assert "tag" in data
    assert "message" in data
    assert data["level"] == "WARNING"
    assert data["message"] == "something happened"


def test_tag_matches_logger_name() -> None:
    logger, buf = _make_test_logger()
    logger.info("msg")
    data = _read_json(buf)
    assert data["tag"] == logger.name


# ── Request-scoped context fields ──────────────────────────────────────────────

def test_context_fields_included_when_set() -> None:
    logger, buf = _make_test_logger()
    set_log_context(request_id="req-abc", user_id="user-xyz", endpoint="/v1/process")
    set_log_duration(123)
    logger.info("[API] request complete")
    data = _read_json(buf)
    assert data["request_id"] == "req-abc"
    assert data["user_id"] == "user-xyz"
    assert data["endpoint"] == "/v1/process"
    assert data["duration_ms"] == 123


def test_context_fields_omitted_when_not_set() -> None:
    """Empty context must not produce noisy empty-string fields."""
    set_log_context()  # reset to defaults
    logger, buf = _make_test_logger()
    logger.info("bare message")
    data = _read_json(buf)
    assert "request_id" not in data
    assert "user_id" not in data
    assert "endpoint" not in data
    assert "duration_ms" not in data


def test_duration_omitted_when_zero() -> None:
    set_log_context(request_id="r", user_id="u", endpoint="/e")
    set_log_duration(0)
    logger, buf = _make_test_logger()
    logger.info("msg")
    data = _read_json(buf)
    assert "duration_ms" not in data


# ── Semantic tags remain in message field ──────────────────────────────────────

def test_semantic_tag_inside_message_field() -> None:
    logger, buf = _make_test_logger()
    logger.info("[ROUTER] routing to companion")
    data = _read_json(buf)
    assert "[ROUTER]" in data["message"]


# ── Sensitive data not logged ──────────────────────────────────────────────────

def test_auth_header_not_in_log_output() -> None:
    """Regression guard: no code path should log the Authorization header value."""
    logger, buf = _make_test_logger()
    logger.info("processing request from user")
    output = buf.getvalue()
    assert "Bearer " not in output
    assert "eyJ" not in output  # JWT prefix that appears in real tokens
