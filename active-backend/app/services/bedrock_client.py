import asyncio
import json
import re
from collections.abc import Callable
from typing import Literal

from anthropic import AsyncAnthropicBedrock

from app.utils import logging as log
from app.utils.errors import AgentError


def _strip_code_fences(text: str) -> str:
    text = re.sub(r"^```(?:json)?\s*\n?", "", text, flags=re.IGNORECASE)
    text = re.sub(r"\n?```\s*$", "", text)
    return text.strip()

_MAX_TOOL_ITERATIONS = 5
_TIMEOUT_SECONDS = 30
_MAX_TOKENS = 1024

ModelTier = Literal["fast", "quality"]


class BedrockClient:
    def __init__(
        self,
        region: str,
        sonnet_model_id: str,
        haiku_model_id: str,
    ) -> None:
        self._region = region
        self._sonnet_model_id = sonnet_model_id
        self._haiku_model_id = haiku_model_id
        self._client: AsyncAnthropicBedrock | None = None
        self._tool_definitions: list[dict] = []
        self._claude_tools: list[dict] = []

    def setup(self, tool_definitions: list[dict]) -> None:
        self._client = AsyncAnthropicBedrock(aws_region=self._region)
        self._tool_definitions = tool_definitions
        self._claude_tools = [
            {
                "name": td["name"],
                "description": td["description"],
                "input_schema": td.get("parameters") or {"type": "object", "properties": {}},
            }
            for td in tool_definitions
        ]

    def _model_for(self, tier: ModelTier) -> str:
        return self._sonnet_model_id if tier == "quality" else self._haiku_model_id

    def _history_to_messages(self, history: list[dict] | None) -> list[dict]:
        if not history:
            return []
        messages = []
        for turn in history:
            role = turn.get("role", "user")
            claude_role = "assistant" if role in ("model", "assistant") else "user"
            text = turn.get("content") or turn.get("text") or ""
            if not text and "parts" in turn:
                parts = turn.get("parts") or []
                text = parts[0].get("text", "") if parts else ""
            if text:
                messages.append({"role": claude_role, "content": text})
        return messages

    async def generate_json(
        self,
        system_prompt: str,
        user_message: str,
        model_tier: ModelTier = "fast",
        max_tokens: int = _MAX_TOKENS,
    ) -> str:
        if not self._client:
            raise AgentError("BedrockClient not initialised — call setup() first")
        try:
            response = await asyncio.wait_for(
                self._client.messages.create(
                    model=self._model_for(model_tier),
                    system=system_prompt,
                    max_tokens=max_tokens,
                    messages=[{"role": "user", "content": user_message}],
                ),
                timeout=_TIMEOUT_SECONDS,
            )
        except asyncio.TimeoutError:
            raise AgentError(
                f"Bedrock routing call timed out after {_TIMEOUT_SECONDS}s",
                {"timeout_seconds": _TIMEOUT_SECONDS},
            )
        text = _strip_code_fences("".join(b.text for b in response.content if b.type == "text"))
        if not text:
            raise AgentError("Bedrock routing returned no text")
        return text

    async def generate_with_tool_loop(
        self,
        system_prompt: str,
        user_message: str,
        history: list[dict] | None,
        tool_executor: Callable[[str, dict], dict],
        model_tier: ModelTier = "fast",
        max_tokens: int = _MAX_TOKENS,
    ) -> str:
        if not self._client:
            raise AgentError("BedrockClient not initialised — call setup() first")

        model_id = self._model_for(model_tier)
        messages = self._history_to_messages(history)
        messages.append({"role": "user", "content": user_message})

        response = None
        for iteration in range(_MAX_TOOL_ITERATIONS):
            kwargs: dict = {
                "model": model_id,
                "system": system_prompt,
                "max_tokens": max_tokens,
                "messages": messages,
            }
            if self._claude_tools:
                kwargs["tools"] = self._claude_tools

            try:
                response = await asyncio.wait_for(
                    self._client.messages.create(**kwargs),
                    timeout=_TIMEOUT_SECONDS,
                )
            except asyncio.TimeoutError:
                raise AgentError(
                    f"Bedrock API call timed out after {_TIMEOUT_SECONDS}s",
                    {"timeout_seconds": _TIMEOUT_SECONDS, "iteration": iteration},
                )

            if response.stop_reason != "tool_use":
                text = "".join(b.text for b in response.content if b.type == "text").strip()
                if not text:
                    raise AgentError(
                        "Bedrock returned empty response",
                        {"stop_reason": response.stop_reason, "iteration": iteration},
                    )
                return text

            tool_results: list[dict] = []
            for block in response.content:
                if block.type != "tool_use":
                    continue
                log.AGENT.info(f"Tool call: {block.name}")
                try:
                    result = await tool_executor(block.name, dict(block.input))
                except Exception as exc:
                    result = {"error": f"{block.name} failed: {exc}"}
                tool_results.append({
                    "type": "tool_result",
                    "tool_use_id": block.id,
                    "content": json.dumps(result),
                })

            assistant_content = []
            for b in response.content:
                if b.type == "text":
                    assistant_content.append({"type": "text", "text": b.text})
                elif b.type == "tool_use":
                    assistant_content.append({
                        "type": "tool_use",
                        "id": b.id,
                        "name": b.name,
                        "input": dict(b.input),
                    })
            messages.append({"role": "assistant", "content": assistant_content})
            messages.append({"role": "user", "content": tool_results})

        log.AGENT.warning(
            f"Tool loop reached max iterations ({_MAX_TOOL_ITERATIONS}), returning partial response"
        )
        if response is None:
            return "I was unable to complete the request after multiple attempts."
        text = "".join(b.text for b in response.content if b.type == "text").strip()
        return text or "I was unable to complete the request after multiple attempts."
