# CLAUDE.md — A.C.T.I.V.E. (Full-Project Context)

> **Read this file before touching any code in this project.** It covers the
> whole codebase — the Flutter mobile client at `../` (a.k.a. `active/`) **and**
> this FastAPI backend at `./` (`active/active-backend/`). The rules in the
> "Hard Rules" sections are non-negotiable.

---

## What A.C.T.I.V.E. is

**Adaptive Context-aware Travel Intelligent Virtual Explorer.** An AR-powered
companion app for solo urban travel. Three things differentiate it from a
generic AI chatbot:

1. **Situated.** Every interaction carries a JSON **Context Packet** with GPS,
   heading, speed, step count, time of day, weather, battery, recent dialogue
   history, and known user preferences. The agent doesn't answer in a vacuum.
2. **Multimodal.** Voice (hold-to-talk STT), AR tap on a building, or text — all
   funnel through the same pipeline and produce the same response shape.
3. **Multi-agent.** A rule-based supervisor routes each request to one of four
   specialized Claude agents over AWS Bedrock (companion / informational /
   monitor / safety) plus a Qdrant-backed semantic memory of past sessions.

The mobile client renders the reply as chat text, speaks `tts_text` through a
chunked Gemini TTS pipeline, drops `map_pins` on the Google Map / AR mini-map,
and optionally draws a safety-scored route polyline.

---

## High-level architecture

```
┌─────────────────────────────────────────────────────────────────────────┐
│  Flutter mobile client  (active/)                                       │
│  • Sensors: GPS, heading, speed, steps, battery, weather, time-of-day   │
│  • Modalities: voice (Google Cloud STT) · AR tap · text                 │
│  • Renderers: chat list · Google Map · ARKit + ARCore Geospatial · TTS  │
│  • MainCompanionMessageController is the single entry to the backend.   │
└──────────────────────────────────┬──────────────────────────────────────┘
                                   │ POST /v1/process (ContextPacket JSON)
                                   ▼
┌─────────────────────────────────────────────────────────────────────────┐
│  FastAPI backend  (active/active-backend/)                              │
│                                                                          │
│  Pre-graph (parallel):                                                  │
│     • ContextRulesTool — fatigue / time / weather / battery signals     │
│     • reverse_geocode  — place-name grounding for the system prompt     │
│                                                                          │
│  LangGraph Supervisor (rule-based, no LLM call):                        │
│     ├── companion        Claude Sonnet 4.5 + all tools + Qdrant memory  │
│     ├── informational    Claude Haiku 4.5  + PlacesTool + SearchNearby  │
│     ├── monitor          Claude Haiku 4.5  + ContextRules + UserProfile │
│     └── safety           Claude Haiku 4.5  + ContextRules + UserProfile │
│                                            + SafetyAgent (route scoring)│
│                                                                          │
│  AgentResponse JSON:                                                    │
│     reply_text · tts_text · map_pins · route_data? · route_intent?      │
│                                                                          │
│  Background tasks: persist turn → Supabase, pre-cache places,           │
│                    extract preferences, store session summary → Qdrant. │
└──────────────────────────────────┬──────────────────────────────────────┘
                                   │
            ┌──────────────────────┴───────────────────────┐
            ▼                                              ▼
     Supabase (PostgreSQL)                         AWS Bedrock
     • Auth (JWT)                                  • Claude Sonnet 4.5
     • user_profiles                               • Claude Haiku 4.5
     • chat_history                                • Titan Embeddings V2

            ▼                       ▼                      ▼
        Redis                    Qdrant            Google Cloud APIs
     • session lock          • session memory       • Places (New)
     • places cache          • Titan embeddings     • Routes
     • routes cache                                 • Geocoding
                                                    • Speech-to-Text
                                                    • Generative Language
                                                      (Gemini 3.1 Flash TTS)
```

For the TTS pipeline specifically, read [`../docs/TTS_PIPELINE.md`](../docs/TTS_PIPELINE.md).

---

## Repository topology

```
active_agentic/
├── ACTIVE_PROJECT_CONTEXT.md          Vision essay (read for "why")
└── active/                            ← The product (Flutter monorepo root)
    ├── README.md                      Flutter client overview + setup
    ├── lib/                           Dart sources (feature-sliced)
    │   ├── core/                      DI, config, theme, routing, session
    │   └── features/
    │       ├── ar_experience/         ARKit + ARCore Geospatial (iOS-only)
    │       ├── auth/                  Supabase + Firebase sign-in
    │       ├── companion/             ContextPacket / response models
    │       ├── main_companion/        Chat UI + entry controller
    │       ├── navigation/            Routes API + SafeRoutingService
    │       ├── places/                Places Nearby Search
    │       ├── profile/               User profile + Supabase sync
    │       └── voice/                 STT (Google Cloud) + TTS (Gemini)
    ├── ios/                           Native iOS (Swift, ARKit)
    │   └── ci_scripts/ci_post_clone.sh   Xcode Cloud env + placeholder injection
    ├── android/, macos/, windows/, web/
    ├── docs/
    │   ├── TTS_PIPELINE.md            Gemini 3.1 Flash TTS deep-dive
    │   └── ops/                       SPEC.md, TASKS.md, DEPLOYMENT_CONTEXT.md
    ├── pubspec.yaml
    └── active-backend/                ← This folder
        ├── README.md                  Backend overview
        ├── CLAUDE.md                  ← You are here (whole-project rules)
        ├── CONTEXT_PACKET.md          Inbound JSON contract
        ├── SYSTEM_PROMPTS.md          Per-mode Claude prompts
        ├── PLAN.md, IMPLEMENTATION.md, TESTING.md
        ├── app/                       FastAPI + LangGraph sources
        ├── tests/                     Pytest + fakes (FakeRedis, FakeBedrock…)
        ├── scripts/verify.sh          MANDATORY post-task verification
        └── docker-compose.yml         FastAPI + Redis + Qdrant
```

---

## Tech stack at a glance

### Mobile (Flutter)

| Layer | Choice |
|---|---|
| Framework | Flutter 3.9+, Dart 3.9 |
| State | `flutter_riverpod` |
| DI | `get_it` (`lib/core/di/service_locator.dart`) |
| HTTP | `dio` (backend) + `http` (Google REST) |
| Maps | `google_maps_flutter`, `flutter_map` (Stadia tiles for AR mini-map) |
| Location | `geolocator`, `geocoding`, `sensors_plus` |
| AR (iOS-only) | ARKit + ARCore Geospatial via Swift platform channels |
| STT | `record` + Google Cloud Speech **v2** REST (`latest_short`, TR/EN language candidates) |
| TTS | Gemini 3.1 Flash TTS REST → WAV → `just_audio` + `audio_session` |
| Auth | `supabase_flutter` + `firebase_auth` + `google_sign_in` + `sign_in_with_apple` |
| Cache | `hive` (POI) + `shared_preferences` (session) |
| Models | `freezed` + `json_serializable` |
| Env | `flutter_dotenv` + `--dart-define` + CI `sed` injection |

### Backend (FastAPI)

| Layer | Choice |
|---|---|
| API | FastAPI (Python 3.11+) |
| Conversational LLM | Anthropic **Claude Sonnet 4.5** via AWS Bedrock |
| Routing / Info / Monitor / Safety LLM | Anthropic **Claude Haiku 4.5** via AWS Bedrock |
| Embeddings | Amazon Titan Text Embeddings V2 (`amazon.titan-embed-text-v2:0`, 512 dims) |
| Multi-agent | LangGraph `StateGraph` over `ActiveState` |
| Database | Supabase (PostgreSQL) |
| Cache + locks | Redis |
| Vector memory | Qdrant (self-hosted) |
| External | Google Places (New), Routes, Geocoding |
| Auth | Supabase JWT middleware on `/v1/*` |
| Rate limit | `slowapi` 30 req/min/session |
| Containerization | Docker Compose (FastAPI + Redis + Qdrant) |

---

## Pipeline contracts

The mobile and backend halves share two pinned contracts.

### Inbound — `ContextPacket`

Schema lives in [`CONTEXT_PACKET.md`](CONTEXT_PACKET.md). The Pydantic model is
`app/models/context_packet.py`. Top-level fields: `user_id`, `session_id`,
`request_id`, `timestamp`, `input{modality,text,language,ar_tap?}`,
`location{lat,lng,accuracy?,heading?,speed?}`, `physical{step_count?,
time_of_day, weather?, battery?}`, `history?`, `preferences?{interests?,
avoidances?, pace?, safety_routing?, voice?}`.

**Phase C — profile source of truth shift.** The Flutter profile (interests,
avoidances, pace, health conditions, dietary needs, likes/dislikes, voice)
lives in Supabase `profiles.profile_data` JSON. The backend fetches it
server-side in the pre-graph parallel stage (Redis-cached 10 min) via
`SupabaseClient.get_user_profile_cached` and threads it into the LangGraph
`ActiveState` as `user_profile: UserProfileRow | None`. All four agent
nodes pass `profile` into `build_context_dict`. The packet's `preferences`
block is **only authoritative for `safety_routing`** (which needs per-request
freshness); the rest is deprecated read-side and only consulted as a
defensive fallback when Supabase is unreachable. Updates flow back through
`SupabaseClient.upsert_user_profile(user_id, patch)` which deep-merges into
the JSON column and invalidates the cache.

**Memory architecture.** Two layers, distinct purposes. **Ordered conversation
history** is the canonical short-term memory: Flutter reads
`chatMessagesProvider` (Riverpod in-memory state), serialises the last
10 turns (4 for proactive `modality == "auto"` monitor calls) into
`packet.history`, and the backend feeds it natively into Claude's
`messages[]` via `build_conversation_history`. This is what resolves
pronouns and follow-up references inside a session. **Qdrant
`session_memories`** is cross-session semantic recall: 512-dim Titan
embeddings of past session summaries, filtered by `user_id`, queried by
the companion (`top_k=3`) and informational (`top_k=2`) nodes
concurrently with prompt construction. The monitor infers the response
language from the history — no `preferred_language` profile field, no
character-set heuristic; defaults to English when history is empty.
See [`active-backend/MEMORY_HANDLING.md`](active-backend/MEMORY_HANDLING.md)
for the full layer breakdown.

**Hard rule:** the schema doc and the Pydantic model **must stay in sync**. Do
not modify one without updating the other — the mobile team depends on this
contract. Add new fields as optional; never break existing ones.

### Outbound — `AgentResponse`

Pydantic model in `app/models/agent_response.py`. Fields:

| Field | Meaning |
|---|---|
| `request_id` | echoes the inbound packet for tracing |
| `mode` | `"informational" \| "companion" \| "monitor" \| "safety"` |
| `reply_text` | full assistant message (markdown allowed) |
| `tts_text` | speakable variant of `reply_text` — markdown / URLs / emoji stripped, abbreviations expanded, Gemini emotion tags preserved (e.g. `[laughs]`). Length matches `reply_text` 1:1 — no truncation. |
| `voice` | Gemini speaker name (Phase A) |
| `performance_prompt` | tone instruction prepended to the spoken text by the Flutter TTS pipeline (Phase A) |
| `suppress` | **Phase D — monitor mode no-op signal.** When `true`, the client MUST treat the response as a no-op: do not render a chat bubble, do not play TTS, do not update the UI. Backend has already skipped `chat_history` persistence and Qdrant memory storage for this turn. Default `false`. |
| `map_pins[]` | `{place_id, label, latitude?, longitude?}` for the map / AR layer |
| `route_data?` | scored route (primary + alternatives) when `safety_routing` is enabled and a route was computed |
| `route_intent?` | destination-only hint when the user opted out of safety routing — the client draws a plain Google route itself |
| `processing_time_ms`, `timestamp` | observability |

### Auth + headers

- Mobile sends `Authorization: Bearer <supabase-jwt>` — validated by
  `middleware/supabase_auth.py`.
- Optionally also `X-API-Key: <BACKEND_API_KEY>` (matched against backend
  `API_KEY`); when the backend `API_KEY` is empty, this header is ignored —
  "dev mode allow all".

### Identity binding (Phase D — non-negotiable)

The auth middleware writes the authenticated `user_id` into
`request.state.user_id`. The `/v1/process` route handler enforces strict
equality with `packet.user_id` and returns **403 `user_id_mismatch`** when
they diverge. Three "loose" sentinels skip the check (`dev-user`,
`api-key-user`, `test-user`) so dev / curl / test workflows keep
working — production JWT clients always derive their packet `user_id`
from the same Supabase auth, so divergence implies a real bug. **The
authenticated id is the ONLY trusted source for memory retrieval, profile
fetch, and chat_history persistence**; never read `user_id` from the body
in production-bearing code paths. The legacy API-key path no longer
trusts body `user_id` either — it always resolves to the static
`api-key-user` regardless of body content.

---

## Mode-routing rules (supervisor)

Implemented in `app/agent/mode_classifier.py`. **No LLM call.** Evaluation order:

1. `input.modality == "ar_tap"` → **informational**
2. `input.modality == "auto"` → **monitor**
3. Safety keywords present **and** `preferences.safety_routing` is on (default) → **safety**
4. Recommendation keywords (`find`, `nearby`, `recommend`, …) → **companion**
5. Short factual starter (`what is`, `when does`, …) with word count < 15 → **informational**
6. Personal/emotional language (`i'm tired`, `tell me about`, …) → **companion**
7. ≥ 4 history turns + word count > 10 → **companion**
8. Word count > 25 → **companion**
9. Default → **companion**

When the user disables safety routing (`preferences.safety_routing = false`):
the supervisor never routes to safety, **and** the companion node's tool
executor blocks `get_route_summary` and instead captures `route_intent` so the
Flutter client can draw a plain Google route via `RoutingService`. The toggle
contract — *off ⇒ never any backend-scored route_data* — is enforced both
server-side (companion node) and defensively client-side (controller).

---

## The TTS-specific contract

The backend's `StreamingTextSegmenter` buffers LLM deltas and commits
sentence/phrase-level segments (90–220 chars) as SSE `tts_text` events. It
refuses to emit while a `[` bracket is still open, so Gemini emotion tags
(`[laughs]`, `[sighs]`, …) always arrive whole in a single segment.
`clean_for_tts()` then strips markdown / URLs / emoji / filler phrases,
expands abbreviations (`Blvd.` → `Boulevard`, `min.` → `minutes`, …), forces
terminal punctuation, and preserves whitelisted emotion tags so the
synthesizer renders them as audio cues. `_strip_emotion_tags()` produces the
sibling `reply_text` (tags removed) — so chat shows clean prose while speech
keeps the cues. **No length truncation:** `tts_text` matches `reply_text` 1:1
(any difference is from the cleaning passes alone). The Flutter
`GeminiTtsRepositoryImpl` takes it from there: one Gemini REST call per
streamed backend segment, played through a `ConcatenatingAudioSource` while
later segments still synthesize, mute via volume (not stop), `audio_session`
configured for speech with `mixWithOthers + duckOthers` so ARKit doesn't seize
the audio graph. Full write-up: [`../docs/TTS_PIPELINE.md`](../docs/TTS_PIPELINE.md).

---

## Conventions

### Backend (Python)

1. **Type everything.** All function signatures must have type hints. All
   request/response bodies use Pydantic v2 models in `app/models/`. No raw
   dicts crossing module boundaries.
2. **Async by default.** Every route handler and every I/O-bound function
   (Bedrock, Supabase, Redis, HTTP, Qdrant) must be `async def`. The
   `anthropic[bedrock]` SDK is natively async; `boto3` (Titan) is sync — wrap
   it in `asyncio.to_thread`.
3. **Tagged logging.** Use `app/utils/logging.py`. Tags: `[API]`, `[AGENT]`,
   `[TOOLS]`, `[CACHE]`, `[DB]`.
4. **No cross-layer imports.** Dependencies flow inward:
   `api → agent → tools → services → models`. `tools/` never imports `api/`.
   `models/` never imports `agent/`. `MemoryService` is only used by nodes and
   route handlers — never by a tool.
5. **Config via environment.** All secrets in `.env`, accessed through
   `app/config.py`. Never hardcode keys/URLs/credentials.
6. **Errors are explicit.** Raise custom exceptions from `app/utils/errors.py`.
   FastAPI handlers convert them to proper HTTP responses. No bare `except:`.

### Mobile (Dart)

1. **Feature-sliced.** Each feature under `lib/features/<feature>/` has its
   own `data/`, `domain/`, `presentation/` sub-tree (Clean Architecture). Core
   plumbing lives in `lib/core/`.
2. **Single entry to backend.** All chat surfaces call
   `MainCompanionMessageController.sendMessage(...)`. Do not bypass it.
3. **Riverpod for state, GetIt for services.** UI talks to providers; providers
   read from GetIt-registered singletons. Don't `new` a repository inside a
   widget.
4. **Env via `resolveX()` helpers.** `lib/core/config/app_env.dart` is the only
   place that reads `.env` / `--dart-define` / CI-injected placeholders. Every
   key has one resolver function.
5. **TTS is optional.** A missing `LATEST_GEMINI_TTS_API_KEY` must never crash
   the app — `GeminiTtsDatasource.synthesize` returns `null` and the chat
   continues silently.
6. **STT credentials are checked before opening the mic.** Don't waste a
   recording only to fail at the POST step.

### Shared

1. **CI injection is by `sed`.** Every key the iOS CI build needs is a token
   like `FOO_PLACEHOLDER` in `lib/core/config/app_env.dart` (and in some Swift
   files), then replaced by `ios/ci_scripts/ci_post_clone.sh`. When you add a
   new key, add: (a) a resolver in `app_env.dart` with a placeholder, (b) the
   `check_required_env` call in the CI script, (c) the `sed` line, (d) the env
   var in the generated `.env` block, and (e) the placeholder in the grep
   warning list.
2. **`CONTEXT_PACKET.md` is the contract.** Mobile and backend changes must
   land together; never let the doc drift.

---

## Hard rules — do not violate

**Backend:**

- **NO hardcoded secrets.** Not in code, not in comments, not in test files.
- **NO multi-agent framework other than LangGraph.** No CrewAI, AutoGen,
  Semantic Kernel. One graph, multiple specialized nodes.
- **NO direct LangGraph wiring outside `app/agent/graph.py`.** Graph topology
  lives in that file only.
- **ALL LLM calls go through Anthropic Claude on AWS Bedrock only.** Haiku 4.5
  for routing/info/monitor/safety, Sonnet 4.5 for companion. Do not introduce
  OpenAI, Gemini, or any other LLM provider on the backend.
- **NO direct Bedrock / Anthropic / boto3 LLM calls outside
  `bedrock_client.py`.** All LLM interaction goes through
  `generate_with_tool_loop` / `generate_json`. Exception: `memory_service.py`
  may call `boto3 bedrock-runtime.invoke_model` for **Titan embeddings only**.
- **NO raw SQL.** Use the Supabase Python client methods.
- **NO modification of `app/models/context_packet.py` without updating
  `CONTEXT_PACKET.md`** (and vice versa).
- **NO blocking I/O.** No `requests`, no `time.sleep()` in async code.
- **`MEMORY_ENABLED` must be `false` in unit tests.** Use `FakeMemoryService`
  from `conftest.py`. Never hit a live Qdrant from `pytest`.
- **`MemoryService` must not be imported by any tool.** Only nodes
  (`app/agent/nodes/`) and route handlers.

**Mobile:**

- **TTS is Gemini 3.1 Flash via Google AI Studio REST.** Do not reintroduce the
  legacy `google_cloud_tts_repository_impl.dart` or the gRPC `cloud_tts.pb*`
  generated files (they were intentionally removed). Do not add a second TTS
  provider without explicit approval.
- **STT is Google Cloud Speech v2 REST with the global `latest_short` model and TR/EN language candidates.** Auth uses a service-account Bearer token loaded from `assets/keys/gcp_credentials.json` plus `GOOGLE_CLOUD_PROJECT_ID`; API-key auth alone does not have `speech.recognizers.recognize`. `useEnhanced` is a v1 field and must not be sent to v2. Endpoint: `speech.googleapis.com/v2/projects/{PROJECT_ID}/locations/global/recognizers/_:recognize`. No streaming gRPC, no Deepgram.
- **All env reads go through `resolveX()` in `app_env.dart`.** Never call
  `dotenv.env[...]` directly from a feature.
- **AR is iOS-only.** Don't add AR code paths to Android/macOS/web; the
  geospatial APIs are wired through `IArNativeDatasource` on iOS only.
- **One controller for chat dispatch.**
  `MainCompanionMessageController.sendMessage` is the only path that builds a
  Context Packet. Do not call `AIAgentRepository.processInteraction` from a
  widget.

**Shared:**

- **NO secrets in git.** `.env`, `assets/keys/gcp_credentials.json`,
  `ios/Flutter/Secrets.xcconfig`, `ios/Flutter/LocalSigning.xcconfig` are all
  gitignored. The `.example` siblings are tracked.

---

## Read-only / off-limits

- `CONTEXT_PACKET.md` — contract with the mobile team. Propose changes via
  discussion, do not unilaterally edit.
- `tests/dummy_packets/` — shared fixtures. Add new ones, do not modify
  existing packets without a stated reason.
- The TTS pipeline files (`active/lib/features/voice/data/audio/`,
  `active/lib/features/voice/data/datasources/gemini_tts_datasource.dart`,
  `active/lib/features/voice/data/services/gemini_flash_tts_api_service.dart`,
  `active/lib/features/voice/data/repositories/gemini_tts_repository_impl.dart`)
  are the established Gemini 3.1 Flash TTS implementation. See
  [`../docs/TTS_PIPELINE.md`](../docs/TTS_PIPELINE.md). Changes here need an
  explicit reason; the legacy Google Cloud TTS gRPC pipeline must not be
  reintroduced.

---

## Running locally

### Backend

```bash
cd active/active-backend
cp .env.example .env                   # fill in AWS, Supabase, Google, Qdrant…
docker compose up --build              # FastAPI :8000, Redis :6379, Qdrant :6333
curl http://localhost:8000/healthz
```

Or without Docker (Redis + Qdrant must be running separately):

```bash
pip install -r requirements.txt
uvicorn app.main:app --reload --port 8000
```

Smoke-test the agent:

```bash
curl -X POST http://localhost:8000/v1/process \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer <supabase-user-jwt>" \
  -d @tests/dummy_packets/istanbul_hagia_sophia.json
```

### Mobile

```bash
cd active
flutter pub get
cp .env.example .env                   # set BASE_URL to your backend
dart run tool/sync_ios_env.dart        # iOS only — writes ios/Flutter/Secrets.xcconfig
flutter run -d ios                     # or: -d android, -d chrome
```

---

## Required environment variables — backend

```
AWS_ACCESS_KEY_ID                 IAM user with Bedrock access
AWS_SECRET_ACCESS_KEY
AWS_REGION                        eu-west-1 / us-east-1 / us-west-2 (model availability)
BEDROCK_AGENT_MODEL_SONNET        us.anthropic.claude-sonnet-4-5-20250929-v1:0
BEDROCK_AGENT_MODEL_HAIKU         us.anthropic.claude-haiku-4-5-20251001-v1:0
BEDROCK_EMBED_MODEL               amazon.titan-embed-text-v2:0
BEDROCK_EMBED_DIMENSIONS          512 (must match Qdrant collection size)
SUPABASE_URL
SUPABASE_SERVICE_KEY              service-role key
SUPABASE_JWT_SECRET               for the auth middleware
REDIS_URL                         redis://localhost:6379/0
GOOGLE_PLACES_API_KEY             Places (New) enabled
GOOGLE_ROUTES_API_KEY             Routes API enabled
QDRANT_URL                        http://qdrant:6333 / http://localhost:6333
QDRANT_API_KEY                    optional
MEMORY_ENABLED                    true for prod/dev, false for unit tests
API_KEY                           optional — mobile X-API-Key shared secret
ENVIRONMENT                       dev | prod
BACKEND_PUBLIC_DOMAIN             required when ENVIRONMENT != dev (CORS)
```

**Prerequisite:** AWS Console → Bedrock → *Model access* for Claude Sonnet 4.5,
Claude Haiku 4.5, and Amazon Titan Text Embeddings V2. `us-east-1` and
`us-west-2` have all three GA.

## Required environment variables — mobile

See [`../README.md`](../README.md). Summary: `BASE_URL`, `BACKEND_API_KEY`,
`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `AR_GEOSPATIAL_API_KEY`,
`GOOGLE_CLOUD_PROJECT_ID` (GCP project used in the v2 endpoint URL),
`LATEST_GEMINI_TTS_API_KEY`, and
`STADIA_MAPS_API_KEY`. Frontend Maps, Routes, Places, and ARCore all use
`AR_GEOSPATIAL_API_KEY`; legacy Maps/Places/Routes keys are not resolved for
those calls.

---

## Verification — MANDATORY

After completing **any** task in this repository, run:

```bash
bash scripts/verify.sh
```

Fix all failures before reporting done. See [`TESTING.md`](TESTING.md) for the
full protocol, test-writing rules, and mock strategy. No prompt from
[`IMPLEMENTATION.md`](IMPLEMENTATION.md) is complete until `verify.sh` passes
clean.

For mobile changes, run `dart analyze` (and `flutter test` where applicable)
on the relevant files before declaring done.

---

## Where to start, by intent

| You want to… | Read first |
|---|---|
| Understand the product vision (the "why") | [`../../ACTIVE_PROJECT_CONTEXT.md`](../../ACTIVE_PROJECT_CONTEXT.md) |
| Add a new backend tool / agent capability | this file + [`PLAN.md`](PLAN.md) + [`SYSTEM_PROMPTS.md`](SYSTEM_PROMPTS.md) |
| Change the inbound JSON | [`CONTEXT_PACKET.md`](CONTEXT_PACKET.md) + `app/models/context_packet.py` |
| Touch chat dispatch on mobile | `active/lib/features/main_companion/presentation/controllers/main_companion_message_controller.dart` |
| Touch the TTS pipeline | [`../docs/TTS_PIPELINE.md`](../docs/TTS_PIPELINE.md) |
| Touch CI / key injection | `active/ios/ci_scripts/ci_post_clone.sh` + `active/lib/core/config/app_env.dart` |
| Run tests | [`TESTING.md`](TESTING.md), then `bash scripts/verify.sh` |
