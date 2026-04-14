import asyncio
from collections.abc import Callable

from google import genai
from google.genai import types

from app.utils import logging as log
from app.utils.errors import AgentError

_MODEL = "gemini-2.5-flash"
_MAX_TOOL_ITERATIONS = 5
_TIMEOUT_SECONDS = 30


class GeminiClient:
    def __init__(self, api_key: str) -> None:
        self._api_key = api_key
        self._client: genai.Client | None = None
        self._tool_definitions: list[dict] = []

    def setup(self, tool_definitions: list[dict]) -> None:
        self._client = genai.Client(api_key=self._api_key)
        self._tool_definitions = tool_definitions

    def _build_tools(self) -> list[types.Tool] | None:
        if not self._tool_definitions:
            return None
        declarations = [
            types.FunctionDeclaration(
                name=td["name"],
                description=td["description"],
                parameters=td.get("parameters"),
            )
            for td in self._tool_definitions
        ]
        return [types.Tool(function_declarations=declarations)]

    def _history_to_contents(self, history: list[dict] | None) -> list[types.Content]:
        if not history:
            return []
        contents = []
        for turn in history:
            role = turn.get("role", "user")
            text = turn.get("parts", [{}])[0].get("text", "") if "parts" in turn else turn.get("text", "")
            contents.append(types.Content(role=role, parts=[types.Part(text=text)]))
        return contents

    async def generate(
        self,
        system_prompt: str,
        user_message: str,
        history: list[dict] | None = None,
    ) -> tuple[str, list[dict]]:
        if not self._client:
            raise AgentError("GeminiClient not initialised — call setup() first")

        contents = self._history_to_contents(history)
        contents.append(types.Content(role="user", parts=[types.Part(text=user_message)]))

        config = types.GenerateContentConfig(
            system_instruction=system_prompt,
            tools=self._build_tools(),
        )

        try:
            response = await asyncio.wait_for(
                asyncio.to_thread(
                    self._client.models.generate_content,
                    model=_MODEL,
                    contents=contents,
                    config=config,
                ),
                timeout=_TIMEOUT_SECONDS,
            )
        except asyncio.TimeoutError:
            raise AgentError(
                f"Gemini API call timed out after {_TIMEOUT_SECONDS}s",
                {"timeout_seconds": _TIMEOUT_SECONDS},
            )

        if not response.candidates:
            raise AgentError("Gemini returned no candidates", {"finish_reason": "unknown"})

        candidate = response.candidates[0]

        # Collect any tool calls from the response
        tool_calls: list[dict] = []
        for part in candidate.content.parts:
            if part.function_call:
                tool_calls.append({
                    "name": part.function_call.name,
                    "args": dict(part.function_call.args),
                })

        # Extract text if present
        text = ""
        for part in candidate.content.parts:
            if part.text:
                text += part.text

        return text, tool_calls

    async def generate_with_tool_loop(
        self,
        system_prompt: str,
        user_message: str,
        history: list[dict] | None,
        tool_executor: Callable[[str, dict], dict],
    ) -> str:
        if not self._client:
            raise AgentError("GeminiClient not initialised — call setup() first")

        contents = self._history_to_contents(history)
        contents.append(types.Content(role="user", parts=[types.Part(text=user_message)]))

        config = types.GenerateContentConfig(
            system_instruction=system_prompt,
            tools=self._build_tools(),
        )

        for iteration in range(_MAX_TOOL_ITERATIONS):
            try:
                response = await asyncio.wait_for(
                    asyncio.to_thread(
                        self._client.models.generate_content,
                        model=_MODEL,
                        contents=contents,
                        config=config,
                    ),
                    timeout=_TIMEOUT_SECONDS,
                )
            except asyncio.TimeoutError:
                raise AgentError(
                    f"Gemini API call timed out after {_TIMEOUT_SECONDS}s",
                    {"timeout_seconds": _TIMEOUT_SECONDS, "iteration": iteration},
                )

            if not response.candidates:
                raise AgentError("Gemini returned no candidates", {"iteration": iteration})

            candidate = response.candidates[0]
            finish_reason = str(candidate.finish_reason) if candidate.finish_reason else ""

            # Collect function calls from this response
            function_calls = [
                part.function_call
                for part in candidate.content.parts
                if part.function_call
            ]

            if not function_calls:
                # No tool calls — extract final text
                text_parts = [p.text for p in candidate.content.parts if p.text]
                final_text = "".join(text_parts).strip()
                if not final_text:
                    if "SAFETY" in finish_reason.upper():
                        raise AgentError(
                            "Gemini blocked response due to safety filters",
                            {"finish_reason": finish_reason},
                        )
                    raise AgentError(
                        "Gemini returned empty response",
                        {"finish_reason": finish_reason, "iteration": iteration},
                    )
                return final_text

            # Execute each tool call and collect results
            function_response_parts: list[types.Part] = []
            for fc in function_calls:
                tool_name = fc.name
                tool_args = dict(fc.args)
                log.AGENT.info(f"Tool call: {tool_name}")
                try:
                    result = await tool_executor(tool_name, tool_args)
                except Exception as exc:
                    result = {"error": f"{tool_name} failed: {exc}"}
                function_response_parts.append(
                    types.Part(
                        function_response=types.FunctionResponse(
                            name=tool_name,
                            response=result,
                        )
                    )
                )

            # Append model turn + tool results to contents for next iteration
            contents.append(candidate.content)
            contents.append(types.Content(role="user", parts=function_response_parts))

        # Exceeded max iterations — return whatever partial text we have
        log.AGENT.warning(f"Tool loop reached max iterations ({_MAX_TOOL_ITERATIONS}), returning partial response")
        text_parts = [p.text for p in candidate.content.parts if p.text]  # type: ignore[possibly-undefined]
        return "".join(text_parts).strip() or "I was unable to complete the request after multiple attempts."
