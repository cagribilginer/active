# IMPLEMENTATION.md — Prompt-by-Prompt Build Guide

> Feed these prompts **one at a time, in order** to your coding agent (Cursor Composer, Claude Code, etc.).
> Each prompt is self-contained and builds on the output of the previous one.
> Wait for the agent to finish and verify the output before moving to the next prompt.
>
> **Prerequisites:** Place `CLAUDE.md`, `PLAN.md`, `CONTEXT_PACKET.md`, `SYSTEM_PROMPTS.md`, and `TESTING.md` in the project root before starting.
>
> **After every prompt**, append this suffix (or just tell Claude Code to read TESTING.md):
> ```
> When done, run `bash scripts/verify.sh` and show me the output. Fix all failures before reporting done.
> ```

---

## Prompt 1 — Project Scaffold & Configuration

```
Read CLAUDE.md in the folder active-backend. Set up the project from scratch following its structure exactly.

Create:
1. The full directory tree shown in CLAUDE.md (all folders, empty __init__.py files where needed)
2. requirements.txt with these pinned dependencies:
   - fastapi
   - uvicorn[standard]
   - pydantic>=2.0
   - pydantic-settings
   - google-genai
   - supabase
   - redis[hiredis]
   - httpx
   - python-dotenv
   - pytest
   - pytest-asyncio
3. .env.example with all five environment variables from CLAUDE.md (empty values, with comments)
4. app/config.py — a pydantic-settings BaseSettings class that reads from .env. Fields: GEMINI_API_KEY, SUPABASE_URL, SUPABASE_SERVICE_KEY, REDIS_URL (default redis://localhost:6379/0), GOOGLE_PLACES_API_KEY. Add a cached function get_settings() that returns a singleton.
5. Dockerfile — Python 3.11-slim, copies requirements, installs deps, runs uvicorn on port 8000
6. docker-compose.yml — two services: "api" (builds from Dockerfile, maps port 8000, depends_on redis, env_file .env) and "redis" (redis:7-alpine, maps port 6379)
7. scripts/verify.sh — copy the full verification script from TESTING.md (the "Consolidated Verify Script" section). Make it executable with chmod +x.

Do not create any application logic yet — just the skeleton, config, containerization, and the verify script.
```

---

## Prompt 2 — Pydantic Models

```
Read CONTEXT_PACKET.md in the project root. It defines the full JSON schema for our input.

Create app/models/context_packet.py:
- A set of nested Pydantic v2 models that exactly match the schema in CONTEXT_PACKET.md
- Top-level model: ContextPacket
- Nested models: InputData, ArTapData, LocationData, PhysicalContext, WeatherData, HistoryTurn, UserPreferences
- All required/optional fields must match the doc. Use appropriate Python types (str, float, int, list[str], etc.)
- Add model_config = ConfigDict(extra="ignore") on ContextPacket so unknown fields from the mobile client don't crash us
- Add a validator on physical.time_of_day to ensure it matches HH:MM format

Create app/models/agent_response.py:
- AgentResponse model with fields:
  - request_id: str
  - mode: Literal["informational", "companion"]
  - reply_text: str (display-formatted response)
  - tts_text: str (clean spoken version, no markdown)
  - ar_overlays: list[ArOverlay] (each has place_id: str, label: str, latitude: float | None, longitude: float | None)
  - processing_time_ms: int
  - timestamp: str (ISO 8601)
- ArOverlay as a separate model

Create app/models/db_models.py:
- ChatHistoryRow model matching the chat_history table in PLAN.md (id, user_id, session_id, role, content, mode, context_snapshot as dict, created_at)
- UserProfileRow model matching the user_profiles table in PLAN.md (user_id, display_name, preferred_language, interests as list[str], avoidances as list[str], pace_preference, visited_place_ids as list[str], updated_at)

Do not import these models anywhere yet. Just define them cleanly with full type hints.
```

---

## Prompt 3 — Dummy Packets & Validation Test

```
Read CONTEXT_PACKET.md for the two example JSON payloads (Istanbul AR tap on Hagia Sophia, and the voice question about being tired).

1. Create tests/dummy_packets/istanbul_hagia_sophia.json — copy the first example exactly from CONTEXT_PACKET.md
2. Create tests/dummy_packets/istanbul_voice_tired.json — copy the second example exactly from CONTEXT_PACKET.md
3. Create tests/test_models.py with pytest tests:
   - test_parse_ar_tap_packet: load istanbul_hagia_sophia.json, parse it into ContextPacket, assert key fields (user_id, modality is "ar_tap", place_id is present, latitude/longitude are floats)
   - test_parse_voice_packet: load istanbul_voice_tired.json, parse into ContextPacket, assert modality is "voice", text contains "tired", step_count > 9000
   - test_invalid_time_format: create a packet dict with time_of_day "3pm", assert it raises ValidationError
   - test_extra_fields_ignored: add an unknown field "foo": "bar" to a valid packet dict, assert it parses without error
   - test_agent_response_serialization: create an AgentResponse instance, call .model_dump_json(), parse it back, assert round-trip equality

Run the tests with: python -m pytest tests/test_models.py -v
Fix any issues until all tests pass.
```

---

## Prompt 4 — Service Clients (Redis, Supabase, Gemini)

```
Read CLAUDE.md for the architectural rules about service clients.

Create app/services/redis_client.py:
- An async RedisClient class
- __init__ takes redis_url string
- async connect() method — creates an async redis connection using redis.asyncio
- async close() method
- async get_cached(key: str) -> dict | None — returns parsed JSON or None on miss. Log "[CACHE] HIT {key}" or "[CACHE] MISS {key}"
- async set_cached(key: str, value: dict, ttl_seconds: int = 86400) -> None — serializes to JSON and sets with TTL. Log "[CACHE] SET {key} ttl={ttl_seconds}s"
- async delete_cached(key: str) -> None

Create app/services/supabase_client.py:
- A SupabaseClient class (sync is fine — the supabase-py client is sync, we'll wrap calls)
- __init__ takes url and service_key, creates the Supabase client
- async insert_chat_turn(row: ChatHistoryRow) -> None — inserts into chat_history table
- async get_chat_history(session_id: str, limit: int = 20) -> list[ChatHistoryRow] — fetches recent turns ordered by created_at
- async get_user_profile(user_id: str) -> UserProfileRow | None — fetches from user_profiles
- async upsert_user_profile(profile: UserProfileRow) -> None — upserts by user_id

Create app/services/gemini_client.py:
- An async GeminiClient class
- __init__ takes api_key string
- setup(tool_definitions: list[dict]) method — configures the genai client and registers tool declarations for function calling
- async generate(system_prompt: str, user_message: str, history: list[dict] | None = None) -> tuple[str, list[dict]] — calls Gemini with the system prompt and conversation. Returns (response_text, tool_calls). The tool_calls list contains dicts with "name" and "args" for any function calls Gemini wants to make.
- async generate_with_tool_loop(system_prompt: str, user_message: str, history: list[dict] | None, tool_executor: callable) -> str — loops: call Gemini → if tool calls, execute them via tool_executor → feed results back → repeat until Gemini returns a final text response. Max 5 iterations to prevent infinite loops. Log "[AGENT] Tool call: {tool_name}" for each call.

For the Gemini client, use the google-genai SDK (google.genai). Use the gemini-2.0-flash model (best free tier balance of speed and quality).

Create app/utils/logging.py:
- A simple tagged logger using Python's logging module
- get_logger(tag: str) function that returns a logger with format: "{tag} {message}"
- Pre-create loggers: API, AGENT, TOOLS, CACHE, DB

Create app/utils/errors.py:
- Custom exceptions: AgentError, ToolError, ExternalAPIError, CacheError, DatabaseError
- Each takes a message and optional detail dict
- A function register_exception_handlers(app: FastAPI) that adds handlers returning JSON error responses with appropriate HTTP status codes (500 for AgentError, 502 for ExternalAPIError, etc.)

Do not wire these together yet. Each module should be independently importable.
```

---

## Prompt 5 — Tools: Base Interface + Context Rules

```
Read PLAN.md, specifically the Phase 2 section on tools.

Create app/tools/base.py:
- An abstract base class Tool with:
  - name: str (property)
  - description: str (property)
  - parameters: dict (property) — returns JSON Schema dict for Gemini function declaration
  - async execute(args: dict) -> dict — abstract method
  - to_gemini_declaration() -> dict — returns {"name": self.name, "description": self.description, "parameters": self.parameters} for registering with Gemini

Create app/tools/context_rules.py:
- A ContextRulesTool(Tool) class
- name: "evaluate_context_rules"
- description: "Evaluate situational signals like time of day, fatigue from step count, weather suitability, and nighttime safety. Call this at the start of every request to understand the user's current physical state."
- Parameters schema: step_count (int, optional), time_of_day (str, required, HH:MM format), weather_condition (str, optional), temperature_c (float, optional), latitude (float, optional), longitude (float, optional)
- execute() method returns a dict with:
  - fatigue_level: "low" (<3000 steps), "moderate" (3000-8000), "high" (>8000), "unknown" (if no step data)
  - time_period: "morning" (6-12), "afternoon" (12-17), "evening" (17-21), "night" (21-6)
  - safety_note: "nighttime_travel" if time_period is "night", else "none"
  - weather_advisory: "stay_dry" if rain/storm, "stay_warm" if cold and temp<5, "stay_cool" if hot and temp>35, "comfortable" otherwise, "unknown" if no weather data
  - recommendation_hint: a short string combining signals, e.g. "User is fatigued in the evening — suggest nearby rest or dining options" or "Morning with good weather — great time for outdoor exploration"

Write tests/test_context_rules.py:
- Test high fatigue (10000 steps) returns "high"
- Test nighttime (23:00) returns safety_note "nighttime_travel"
- Test rain weather returns "stay_dry"
- Test missing optional fields don't crash

Run tests, fix until green.
```

---

## Prompt 6 — Tools: Google Places (with Redis Cache)

```
Create app/tools/places.py:
- A PlacesTool(Tool) class
- Constructor takes a RedisClient instance and a Google Places API key
- name: "get_place_details"
- description: "Fetch details about a place by its Google Place ID. Use this when the user taps on a building in AR or asks about a specific location. Returns name, address, rating, types, editorial summary, opening hours, and price level."
- Parameters schema: place_id (str, required)
- execute() method:
  1. Check Redis cache with key "place:{place_id}"
  2. If cache hit, return cached data immediately
  3. If cache miss, call Google Places API (New) — use httpx async client
     - Endpoint: https://places.googleapis.com/v1/places/{place_id}
     - Headers: X-Goog-Api-Key, X-Goog-FieldMask
     - Field mask: displayName,formattedAddress,rating,types,editorialSummary,regularOpeningHours,priceLevel,location,photos
  4. Parse response into a clean dict with keys: name, address, rating, types (list), summary, opening_hours (formatted string or null), price_level, latitude, longitude, photo_urls (list, constructed from photo resource names)
  5. Cache the result in Redis with 24h TTL
  6. Return the dict
- Handle errors gracefully: if Places API returns 404, return {"error": "place_not_found"}. If 5xx, raise ExternalAPIError.

Also create a small helper: format_opening_hours(hours_dict) -> str | None that takes the regularOpeningHours object from Places API and returns a human-readable string like "Open today 9:00 AM – 5:00 PM" or "Closed now, opens tomorrow at 8:00 AM" based on the current time. If parsing fails, return None.

Write tests/test_places.py:
- Mock httpx to return a realistic Places API response for Hagia Sophia
- Test that first call hits API, second call hits cache
- Test that 404 returns place_not_found error dict
- Test format_opening_hours with sample data

Run tests, fix until green.
```

---

## Prompt 7 — Tools: User Profile

```
Create app/tools/user_profile.py:
- A UserProfileTool(Tool) class
- Constructor takes a SupabaseClient instance
- name: "get_user_profile"
- description: "Read the user's profile including their interests, avoidances, pace preference, and previously visited places. Use this to personalize recommendations and avoid suggesting things the user dislikes."
- Parameters schema: user_id (str, required)
- execute() method:
  1. Call supabase_client.get_user_profile(user_id)
  2. If found, return the profile as a dict (interests, avoidances, pace_preference, visited_place_ids)
  3. If not found, return a default profile: {"interests": [], "avoidances": [], "pace_preference": "moderate", "visited_place_ids": [], "is_new_user": true}

Also create a second tool class in the same file:

- UpdateUserProfileTool(Tool)
- name: "update_user_profile"
- description: "Update the user's profile with new inferred preferences. Use this when you learn something new about the user's preferences from the conversation — for example, if they express interest in street food or dislike for crowded places."
- Parameters schema: user_id (str, required), add_interests (list[str], optional), add_avoidances (list[str], optional), add_visited_place_ids (list[str], optional), pace_preference (str, optional)
- execute() method:
  1. Fetch current profile
  2. Merge new values (append to lists, deduplicate, update pace if provided)
  3. Upsert via supabase_client.upsert_user_profile()
  4. Return the updated profile dict

Write tests/test_user_profile.py:
- Mock Supabase client
- Test get returns default for unknown user
- Test get returns stored profile for known user
- Test update merges interests correctly (no duplicates)
- Test update creates profile for new user

Run tests, fix until green.
```

---

## Prompt 8 — Mode Classifier

```
Read SYSTEM_PROMPTS.md, specifically the "Mode Switching Logic" section. It contains the exact classification rules and a Python implementation.

Create app/agent/mode_classifier.py:
- A function classify_mode(packet: ContextPacket) -> Literal["informational", "companion"]
- Implement the exact rule chain from SYSTEM_PROMPTS.md:
  1. AR tap with no text → informational
  2. AR tap with text → informational
  3. Auto modality → companion
  4. Short factual questions (<15 words, starts with factual starters) → informational
  5. Emotional/personal language (check for personal signals) → companion
  6. Long conversation history (>=4 turns) + moderate message length (>10 words) → companion
  7. Long message (>25 words) → companion
  8. Default → informational

Write tests/test_mode_classifier.py with these cases:
- AR tap, no text → informational
- AR tap, with question "when was this built?" → informational
- Auto modality → companion
- "What is the Blue Mosque?" → informational
- "I'm tired and hungry, any suggestions for a cozy place?" → companion
- Short message "hello" with no history → informational
- Long message (30+ words) about their travel experience → companion
- 5-turn history + 12-word message → companion
- "Where is the nearest bathroom?" → informational
- "Tell me about the history of this neighborhood, I'm really curious" → companion

Run tests, fix until green.
```

---

## Prompt 9 — System Prompts & Prompt Assembly

```
Read SYSTEM_PROMPTS.md in full. It contains the complete prompt texts.

Create app/agent/prompts.py:
- A string constant SHARED_PREAMBLE containing the shared preamble from SYSTEM_PROMPTS.md. Use Python format string placeholders for the context variables: {latitude}, {longitude}, {time_of_day}, {weather_condition}, {temperature_c}, {step_count}, {fatigue_level}, {safety_note}, {interests}, {avoidances}, {pace}
- A string constant INFORMATIONAL_BLOCK containing the full informational mode prompt from SYSTEM_PROMPTS.md
- A string constant COMPANION_BLOCK containing the full companion mode prompt from SYSTEM_PROMPTS.md

- A function build_context_dict(packet: ContextPacket, context_rules_output: dict) -> dict that extracts all template variables from the packet and context rules output into a flat dict matching the placeholder names. Handle missing optional fields gracefully (use "unknown" or "not available" for missing weather, etc.)

- A function build_system_prompt(mode: str, context: dict) -> str that:
  1. Formats SHARED_PREAMBLE with the context dict
  2. Appends the appropriate mode block
  3. Returns the full system prompt string

- A function build_conversation_history(packet: ContextPacket) -> list[dict] that converts packet.history into the format expected by Gemini: [{"role": "user", "parts": [{"text": "..."}]}, {"role": "model", "parts": [{"text": "..."}]}]. Note: Gemini uses "model" not "assistant".

Write a simple test that builds a prompt with the Hagia Sophia dummy packet and asserts:
- The prompt contains "INFORMATIONAL" (since it's an AR tap)
- The prompt contains the latitude from the packet
- The prompt contains "moderate" fatigue (6200 steps)

Run tests, fix until green.
```

---

## Prompt 10 — Agent Runner

```
Read CLAUDE.md for the pipeline flow and architectural rules.

Create app/agent/runner.py:
- An AgentRunner class
- Constructor takes: gemini_client (GeminiClient), tools (dict[str, Tool]) — a name-to-tool mapping
- async run(packet: ContextPacket, mode: str, system_prompt: str) -> AgentResponse:
  1. Build conversation history from packet
  2. Build user message:
     - If modality is "ar_tap" and text is empty: "The user tapped on a building in AR. Place ID: {place_id}. Tell them about this place."
     - If modality is "ar_tap" and text is present: "The user tapped on a building in AR (Place ID: {place_id}) and asked: {text}"
     - If modality is "auto": "System trigger: {text}. Generate a proactive message for the user."
     - Otherwise: the text as-is
  3. Define a tool_executor function that takes (tool_name: str, args: dict) -> dict and dispatches to self.tools[tool_name].execute(args). Log each call.
  4. Call gemini_client.generate_with_tool_loop(system_prompt, user_message, history, tool_executor)
  5. Post-process the response:
     - reply_text = the raw response
     - tts_text = clean_for_tts(reply_text) — strip markdown, bullet points, URLs, write out numbers, collapse extra whitespace
     - ar_overlays = extract_ar_overlays(reply_text, tool_results) — pull place_ids and labels from any Places tool results that were used
  6. Return an AgentResponse with all fields populated

Create helper functions in the same file:
- clean_for_tts(text: str) -> str — removes markdown bold/italic, bullet points, numbered lists, URLs, replaces "\n\n" with a pause-length space. Writes out common abbreviations (St. → Street, etc.)
- extract_ar_overlays(response_text: str, tool_results: list[dict]) -> list[ArOverlay] — for each Places tool result that was fetched during this request, create an ArOverlay with place_id, name as label, and lat/lng

Write tests/test_runner.py:
- Test clean_for_tts strips markdown and URLs
- Test clean_for_tts handles plain text without mangling it
- Test extract_ar_overlays creates overlays from tool results
- Test that if no tools were called, ar_overlays is empty

Run tests, fix until green.
```

---

## Prompt 11 — FastAPI Route & App Wiring

```
Now wire everything together.

Create app/main.py:
- FastAPI app with title "A.C.T.I.V.E. Backend", version "0.1.0"
- Add CORS middleware (allow all origins for dev — we'll lock this down later)
- Lifespan context manager that:
  - On startup: initializes RedisClient, SupabaseClient, GeminiClient from settings. Creates all Tool instances. Creates AgentRunner. Stores them in app.state.
  - On shutdown: closes Redis connection.
- Register exception handlers from utils/errors.py
- Include the v1 router

Create app/api/v1/routes.py:
- A single route: POST /v1/process
- Accepts ContextPacket as the request body
- Flow:
  1. Start timer
  2. Run context_rules tool with signals from the packet (this is a pre-agent call, not a Gemini tool call — we want the output for prompt building)
  3. Classify mode using mode_classifier
  4. Build context dict and system prompt
  5. Call agent_runner.run(packet, mode, system_prompt)
  6. Calculate processing_time_ms
  7. Schedule background tasks:
     - Persist chat turn (user message + assistant response) to Supabase
     - If any profile updates were inferred, upsert to user_profiles
  8. Return AgentResponse
- Add a health check route: GET /v1/health that returns {"status": "ok", "redis": true/false}

After creating these files, verify the app starts:
  uvicorn app.main:app --reload --port 8000

Then test with:
  curl http://localhost:8000/v1/health

Do NOT test /v1/process yet — we need the .env configured with real keys first.
```

---

## Prompt 12 — Integration Test with Mock Gemini

```
We need to verify the full pipeline works end-to-end without real API keys.

Create tests/conftest.py with shared fixtures:
- A fixture that loads the Hagia Sophia dummy packet as a dict
- A fixture that loads the voice/tired dummy packet as a dict
- A mock_gemini_client fixture that returns a fake GeminiClient where:
  - generate_with_tool_loop first calls the tool_executor with ("evaluate_context_rules", {appropriate args}), then ("get_place_details", {"place_id": "..."}), then ("get_user_profile", {"user_id": "..."}), and finally returns a fake response string: "The Hagia Sophia was built in 537 AD as a cathedral. It's one of Istanbul's most iconic landmarks."
- A mock_redis fixture that uses a simple in-memory dict instead of real Redis
- A mock_supabase fixture that stores data in memory dicts

Create tests/test_routes.py:
- Use FastAPI TestClient with dependency overrides to inject mock services
- test_process_ar_tap: POST the Hagia Sophia packet, assert:
  - 200 status
  - response has mode "informational"
  - reply_text is non-empty
  - tts_text contains no markdown
  - request_id matches the input
  - processing_time_ms is a positive int
- test_process_voice_companion: POST the voice/tired packet, assert:
  - 200 status
  - response has mode "companion"
  - reply_text is non-empty
- test_invalid_packet: POST a malformed JSON, assert 422
- test_health_check: GET /v1/health, assert 200

Run: python -m pytest tests/ -v
Fix until all tests pass.
```

---

## Prompt 13 — TTS Post-Processing Refinement

```
Improve the clean_for_tts function in app/agent/runner.py. The TTS output needs to be natural spoken text that sounds good through earbuds.

Update clean_for_tts(text: str) -> str to handle:
1. Remove all markdown: **bold**, *italic*, `code`, [links](url), ![images](url), ### headers
2. Remove bullet points (-, *, •) and numbered lists (1., 2., etc.) — convert to flowing sentences joined by commas or "and"
3. Remove URLs entirely
4. Write out numbers: "537" → "five hundred and thirty-seven", "15" → "fifteen" (for numbers under 100). Keep larger numbers or years as digits since TTS engines handle those well. Actually — keep ALL numbers as digits, TTS engines handle them better than written-out words. Just ensure there's no weird formatting around them.
5. Expand common abbreviations: "St." → "Street" (but not "St." at the start of a saint name — that's tricky, leave it), "Blvd." → "Boulevard", "Ave." → "Avenue", "min." → "minutes", "hr." → "hours", "approx." → "approximately"
6. Replace em dashes (—) with commas for natural pausing
7. Collapse multiple spaces and newlines into single spaces
8. Strip leading/trailing whitespace
9. Ensure the text ends with proper punctuation (., !, or ?)

Write thorough tests in tests/test_tts.py:
- Test markdown stripping (bold, italic, links, headers)
- Test bullet point conversion
- Test URL removal
- Test abbreviation expansion
- Test em dash replacement
- Test that clean text passes through unchanged
- Test multi-paragraph text collapses to single paragraph

Run tests, fix until green.
```

---

## Prompt 14 — Background Tasks & Side Effects

```
Create app/services/side_effects.py — a module for all post-response async work.

Functions:

1. async persist_conversation_turn(
       supabase: SupabaseClient,
       packet: ContextPacket,
       response: AgentResponse
   ) -> None:
   - Create a ChatHistoryRow for the user's message (role="user", content=packet.input.text)
   - Create a ChatHistoryRow for the assistant's response (role="assistant", content=response.reply_text)
   - Insert both via supabase.insert_chat_turn()
   - context_snapshot should be a trimmed version of the packet: just user_id, session_id, modality, location, time_of_day, step_count (not the full history to save space)
   - Log "[DB] Persisted turn for session {session_id}"

2. async update_profile_from_conversation(
       supabase: SupabaseClient,
       user_id: str,
       tool_results: list[dict]
   ) -> None:
   - Check if the UpdateUserProfileTool was called during this request
   - If yes, the profile was already updated by the tool — log and skip
   - If no, check tool_results for Places lookups — add those place_ids to visited_place_ids
   - Upsert the profile
   - Log "[DB] Updated profile for {user_id}"

3. async precache_mentioned_places(
       places_tool: PlacesTool,
       response_text: str
   ) -> None:
   - Use a regex to find Google Place ID patterns in the response text (ChIJ...)
   - For each found ID, check if it's already cached
   - If not, fetch and cache it
   - This is best-effort — don't crash on errors, just log warnings
   - Log "[CACHE] Pre-cached {n} places"

Update app/api/v1/routes.py to schedule these three functions as FastAPI BackgroundTasks after the response is returned. Make sure the response is sent to the client BEFORE the side effects run.

No new tests needed for this prompt — the integration tests from Prompt 12 cover the happy path. Just make sure existing tests still pass.
```

---

## Prompt 15 — Error Handling & Resilience

```
Go through the entire codebase and add proper error handling. Read CLAUDE.md for the error handling philosophy.

1. app/services/gemini_client.py:
   - Add a 30-second timeout on Gemini API calls
   - If Gemini returns an empty response or a safety block, raise AgentError with details
   - If the tool loop exceeds 5 iterations, break and return whatever partial response exists with a warning log

2. app/tools/places.py:
   - If Google Places API returns 5xx, retry once after 1 second, then raise ExternalAPIError
   - If Redis is unavailable (connection refused), skip caching and proceed with direct API call. Log "[CACHE] Redis unavailable, skipping cache" as a warning — do not crash.
   - If the place_id is malformed (doesn't start with "ChIJ" or similar), return error dict immediately without calling the API

3. app/tools/user_profile.py:
   - If Supabase is unreachable, return the default profile with a flag "profile_source": "default_fallback"
   - Log the error but don't crash the request

4. app/api/v1/routes.py:
   - Wrap the entire /v1/process handler in a try/except that catches Exception and returns a 500 JSON response with request_id and a generic message (never expose internal errors to the client)
   - Add request logging middleware: log "[API] POST /v1/process user={user_id} mode={mode} time={processing_time_ms}ms" for every request

5. app/agent/runner.py:
   - If a tool execution fails, feed the error message back to Gemini as the tool result: {"error": "tool_name failed: reason"}. This lets the agent adapt (e.g., "I wasn't able to look up details for that building, but based on its location...") rather than crashing.

Run all tests to ensure nothing is broken: python -m pytest tests/ -v
```

---

## Prompt 16 — Rate Limiting & Request Validation

```
Add basic rate limiting and request validation.

1. Install slowapi (add to requirements.txt): slowapi

2. In app/main.py:
   - Add SlowAPI rate limiter, keyed by user_id from the request body
   - Apply rate limit of 30 requests per minute to POST /v1/process
   - When rate limited, return 429 with a clear JSON message: {"error": "rate_limited", "detail": "Maximum 30 requests per minute", "retry_after_seconds": 60}

3. In app/api/v1/routes.py:
   - Add request size validation: reject payloads larger than 100KB (return 413)
   - Add a check: if packet.history has more than 50 turns, trim to the most recent 20 and log a warning
   - Add a check: if packet.input.text is longer than 2000 characters, truncate to 2000 and log a warning

4. Add a simple API key auth for the mobile client:
   - Add API_KEY to config.py and .env.example
   - Create a FastAPI dependency that checks for header "X-API-Key" and validates it against the config
   - Apply this dependency to the /v1/process route only (not /v1/health)
   - If missing or invalid, return 401

Run all tests — update test fixtures to include the API key header where needed.
```

---

## Prompt 17 — Final Verification & Cleanup

```
Final pass — read CLAUDE.md and verify compliance.

1. Check every file for hardcoded secrets, URLs, or API keys. Replace any with config references.

2. Verify import structure — no cross-layer imports:
   - tools/ must not import from api/
   - models/ must not import from agent/
   - Dependencies flow: api → agent → tools → services → models
   Run: grep -r "from app.api" app/tools/ app/models/ app/agent/ — should return nothing
   Run: grep -r "from app.agent" app/models/ — should return nothing

3. Verify all functions have type hints:
   Run: grep -r "def " app/ | grep -v "-> " — review any functions missing return type hints and fix them

4. Verify all async I/O:
   Run: grep -r "import requests" app/ — should return nothing (we use httpx)
   Run: grep -r "time.sleep" app/ — should return nothing

5. Verify tagged logging is used consistently:
   Run: grep -r "print(" app/ — should return nothing (use logger, not print)

6. Run the full test suite: python -m pytest tests/ -v --tb=short
   Fix any failures.

7. Add a README.md at the project root with:
   - One-paragraph project description
   - Quick start (docker compose up, or manual setup)
   - How to run tests
   - Link to the four reference docs (CLAUDE.md, PLAN.md, CONTEXT_PACKET.md, SYSTEM_PROMPTS.md)

8. Make sure .gitignore includes: .env, __pycache__/, .pytest_cache/, *.pyc, .venv/
```

---

## Post-Build: Manual Testing Checklist

After all prompts are done and tests pass, do these manual tests with real API keys:

```bash
# 1. Copy .env.example to .env and fill in real keys
cp .env.example .env

# 2. Start services
docker compose up --build

# 3. Test health
curl http://localhost:8000/v1/health

# 4. Test AR tap (informational mode)
curl -X POST http://localhost:8000/v1/process \
  -H "Content-Type: application/json" \
  -H "X-API-Key: your-api-key" \
  -d @tests/dummy_packets/istanbul_hagia_sophia.json | python -m json.tool

# 5. Test voice (companion mode)
curl -X POST http://localhost:8000/v1/process \
  -H "Content-Type: application/json" \
  -H "X-API-Key: your-api-key" \
  -d @tests/dummy_packets/istanbul_voice_tired.json | python -m json.tool

# 6. Verify in Supabase dashboard:
#    - chat_history table has new rows
#    - user_profiles table has an entry for usr_mert_42

# 7. Verify Redis caching:
docker exec -it active-backend-redis-1 redis-cli
> KEYS place:*
# Should show the Hagia Sophia place ID cached
docker exec -it active-backend-redis-1 redis-cli KEYS "place:*"

# 8. Test rate limiting: run 31 rapid requests and confirm the 31st returns 429
```

---

## Sequence Summary

| # | What it builds | Tests? |
|---|---|---|
| 1 | Scaffold, config, Docker | — |
| 2 | Pydantic models | — |
| 3 | Dummy packets, model tests | ✅ |
| 4 | Redis, Supabase, Gemini clients + logging + errors | — |
| 5 | Tool base class + context rules tool | ✅ |
| 6 | Places tool with caching | ✅ |
| 7 | User profile tools | ✅ |
| 8 | Mode classifier | ✅ |
| 9 | Prompt templates + assembly | ✅ |
| 10 | Agent runner + TTS cleaning + overlay extraction | ✅ |
| 11 | FastAPI app wiring + route | — |
| 12 | Full integration test with mocks | ✅ |
| 13 | TTS post-processing refinement | ✅ |
| 14 | Background tasks (DB persist, profile update, pre-cache) | — |
| 15 | Error handling & resilience | ✅ (re-run) |
| 16 | Rate limiting, validation, API key auth | ✅ (update) |
| 17 | Final compliance check & cleanup | ✅ (full suite) |
