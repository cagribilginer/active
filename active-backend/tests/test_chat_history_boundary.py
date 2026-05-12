"""
Static-analysis guard: ``chat_history`` is write-only from the request path.

Per the project memory contract (CLAUDE.md), Supabase ``chat_history`` is
persisted for logging / analytics, but it must NEVER be read into prompt
assembly or LLM reasoning context — Qdrant is the sole reasoning-memory
source. This test walks every Python module under ``app/agent/`` and
fails if any of them imports or calls ``get_chat_history``.

If you legitimately need to add a chat-history-aware analytics endpoint
in the future, put it under ``app/api/`` (not ``app/agent/``) and update
this test to whitelist that module.
"""
from __future__ import annotations

import ast
from pathlib import Path

# Repo root → backend root → app/agent
_AGENT_DIR: Path = Path(__file__).resolve().parent.parent / "app" / "agent"

_FORBIDDEN_NAME: str = "get_chat_history"


def _walk_python_files(root: Path) -> list[Path]:
    return [p for p in root.rglob("*.py") if p.is_file()]


def _module_uses_forbidden_name(path: Path) -> list[str]:
    """Return a list of human-readable reasons this file references the
    forbidden name, or [] if clean."""
    reasons: list[str] = []
    source = path.read_text(encoding="utf-8")
    try:
        tree = ast.parse(source, filename=str(path))
    except SyntaxError:  # pragma: no cover — would have failed lint
        return [f"unparseable: {path}"]

    for node in ast.walk(tree):
        # `from app.services.supabase_client import get_chat_history`
        if isinstance(node, ast.ImportFrom):
            for alias in node.names:
                if alias.name == _FORBIDDEN_NAME:
                    reasons.append(
                        f"{path.name}:{node.lineno} imports `{_FORBIDDEN_NAME}` "
                        f"from {node.module!r}"
                    )
        # `supabase.get_chat_history(...)` or any attribute access
        if isinstance(node, ast.Attribute) and node.attr == _FORBIDDEN_NAME:
            reasons.append(
                f"{path.name}:{node.lineno} accesses `.{_FORBIDDEN_NAME}` on "
                f"{ast.unparse(node.value) if hasattr(ast, 'unparse') else '<expr>'}"
            )
        # Bare `get_chat_history(...)` call (after a `from ... import` we missed,
        # or via a local rebinding).
        if isinstance(node, ast.Name) and node.id == _FORBIDDEN_NAME:
            reasons.append(
                f"{path.name}:{node.lineno} references bare name "
                f"`{_FORBIDDEN_NAME}`"
            )
    return reasons


def test_app_agent_does_not_read_chat_history() -> None:
    files = _walk_python_files(_AGENT_DIR)
    assert files, f"no python files found under {_AGENT_DIR}"

    offenders: dict[str, list[str]] = {}
    for path in files:
        reasons = _module_uses_forbidden_name(path)
        if reasons:
            offenders[str(path.relative_to(_AGENT_DIR.parent.parent))] = reasons

    assert not offenders, (
        "chat_history must remain write-only from the LLM/reasoning path. "
        "Found references in app/agent/:\n"
        + "\n".join(
            f"  {file}\n    " + "\n    ".join(reasons)
            for file, reasons in offenders.items()
        )
        + "\n\nIf this is intentional (e.g. you've added a non-prompt-path "
        "analytics module under app/agent), update "
        "tests/test_chat_history_boundary.py to whitelist that module."
    )
