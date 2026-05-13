# A.C.T.I.V.E. — Backend

**Adaptive Context-aware Travel Intelligent Virtual Explorer.**
FastAPI service for an AR-powered solo-travel companion. Accepts a JSON Context Packet from the Flutter mobile client, routes it through a **LangGraph** supervisor to specialized **Claude 4.5 (AWS Bedrock)** agents, and returns structured JSON (`reply_text`, `tts_text`, `map_pins`, optional `route_data` / `route_intent`) used by the chat UI, the map layer, and the on-device TTS pipeline.

> New coding agent? Read [`CLAUDE.md`](CLAUDE.md) before editing anything in this repo. It is the authoritative description of the whole project (backend + mobile + TTS) and the rules you must follow. The full-stack docs index is at the bottom of this file.

---

## What this service does

```
ContextPacket (mobile)
        │
        ▼
POST /v1/process  (FastAPI, Supabase JWT auth, 30 req/min, 100 KB cap)
        │
        ▼
Pre-graph: ContextRulesTool + reverse_geocode (parallel)
        │
        ▼
LangGraph supervisor  (rule-based mode classifier — no LLM call)
        ├── companion        Claude Sonnet 4.5 + all tools + Qdrant memory
        ├── informational    Claude Haiku 4.5 + PlacesTool + SearchNearbyPlacesTool
        ├── monitor          Claude Haiku 4.5 + ContextRulesTool + UserProfileTool
        └── safety           Claude Haiku 4.5 + ContextRulesTool + UserProfileTool + SafetyAgent
        │
        ▼
AgentResponse JSON  →  Flutter client renders chat + pins + TTS
                       BackgroundTask persists conversation + memory summary
```

Auxiliary routes:

| Route | Purpose |
|---|---|
| `POST /v1/process` | Main conversational endpoint. |
| `POST /v1/navigate` | Direct safety-scored route computation (Google Routes API + Bedrock SafetyAgent). |
| `POST /v1/monitor/check-location` | Location safety check (used by background monitor). |
| `POST /v1/monitor/evaluate-routes` | Score a list of candidate routes. |
| `GET  /healthz` | Liveness probe with short git SHA. |

---

## Tech stack

| Layer | Choice |
|---|---|
| API | FastAPI (Python 3.11+) |
| Conversational LLM | **Anthropic Claude Sonnet 4.5** via AWS Bedrock (CompanionAgent) |
| Routing / Info / Monitor / Safety LLM | **Anthropic Claude Haiku 4.5** via AWS Bedrock |
| Embeddings | Amazon Titan Text Embeddings V2 (`amazon.titan-embed-text-v2:0`, 512 dims) |
| Multi-agent orchestration | LangGraph (`StateGraph` over `ActiveState`) |
| Database | Supabase (PostgreSQL) — auth, profiles, chat history |
| Cache + session lock | Redis |
| Vector memory | Qdrant (self-hosted, Docker image) |
| External APIs | Google Places (New), Google Routes API, Google Geocoding |
| Auth | Supabase JWT validation middleware on `/v1/*` |
| Rate limit | `slowapi` (30 req/min per session) |
| Containerization | Docker Compose (FastAPI + Redis + Qdrant) |

Model tier is selected per call: `BedrockClient.generate_*(..., model_tier="fast" | "quality")`. `fast` → Haiku (512 max tokens for info/safety, 256 for monitor); `quality` → Sonnet (1024). The supervisor is **rule-based** (`app/agent/mode_classifier.py`) — no LLM call, instant routing.

---

## Repository layout

```
active-backend/
├── app/
│   ├── main.py                       FastAPI app, lifespan, CORS, version probe
│   ├── config.py                     Pydantic-Settings (.env loader)
│   ├── api/
│   │   ├── dependencies.py           slowapi limiter
│   │   └── v1/
│   │       ├── routes.py             POST /v1/process — graph entry
│   │       ├── navigate.py           POST /v1/navigate — safe routing
│   │       └── monitor_routes.py     POST /v1/monitor/* — background checks
│   ├── agent/
│   │   ├── graph.py                  LangGraph StateGraph + ActiveState
│   │   ├── mode_classifier.py        Rule-based supervisor (no LLM)
│   │   ├── prompts.py                System-prompt templates
│   │   ├── runner.py                 TTS cleaner + map-pin extractor + JSON unwrap
│   │   └── nodes/
│   │       ├── supervisor.py
│   │       ├── companion.py          All tools + Qdrant memory injection
│   │       ├── info.py               Places-only
│   │       ├── monitor.py            Context rules + profile
│   │       └── safety.py             Context rules + profile + SafetyAgent
│   ├── tools/
│   │   ├── base.py                   Abstract Tool
│   │   ├── places.py                 Google Places (New) — details + search-nearby
│   │   ├── routes.py                 GetRouteSummaryTool (Routes API + safety scoring)
│   │   ├── user_profile.py           Read + upsert Supabase profile
│   │   └── context_rules.py          Fatigue / time-of-day / weather / battery rules
│   ├── models/
│   │   ├── context_packet.py         Inbound contract (pinned to CONTEXT_PACKET.md)
│   │   ├── agent_response.py         Outbound contract (reply, tts, pins, routes)
│   │   ├── safety.py                 Safety scoring models
│   │   └── db_models.py              Supabase table shapes
│   ├── services/
│   │   ├── bedrock_client.py         Claude Haiku/Sonnet tool-loop wrapper
│   │   ├── memory_service.py         Qdrant + Titan embeddings (MEMORY_ENABLED flag)
│   │   ├── redis_client.py           Redis + session lock helpers
│   │   ├── supabase_client.py        Supabase client + helpers
│   │   ├── geocoding.py              Reverse geocode for prompt grounding
│   │   ├── route_navigation.py       Safe-route service used by /v1/navigate
│   │   ├── routes_client.py          Google Routes API HTTP client
│   │   ├── side_effects.py           BackgroundTask persisters
│   │   └── safety/
│   │       ├── safety_agent.py       Route + location safety scoring
│   │       └── bedrock_reasoner.py   Bedrock-backed safety reasoning
│   ├── middleware/
│   │   └── supabase_auth.py          Supabase JWT validation
│   └── utils/
│       ├── logging.py                Tagged loggers [API], [AGENT], [TOOLS], [CACHE], [DB]
│       └── errors.py                 Custom exceptions + handlers
├── tests/
│   ├── dummy_packets/                Realistic ContextPacket fixtures
│   ├── conftest.py                   Fake Redis / Supabase / Bedrock / Memory
│   └── test_*.py                     Graph, tools, routes, memory, safety, etc.
├── scripts/
│   ├── verify.sh                     Lint + tests + smoke checks (MANDATORY before "done")
│   └── debug_input.py
├── docker-compose.yml                FastAPI + Redis + Qdrant
├── Dockerfile
├── requirements.txt
├── .env.example
├── README.md                         You are here
├── CLAUDE.md                         Full-project rules (read first)
├── CONTEXT_PACKET.md                 Inbound JSON contract (mobile ↔ backend)
├── SYSTEM_PROMPTS.md                 Per-mode Bedrock system prompts
├── PLAN.md                           Roadmap / open sprints
├── IMPLEMENTATION.md                 Sprint-by-sprint prompts
└── TESTING.md                        Mock strategy + verify.sh protocol
```

---

## Quick start

### Docker (recommended)

```bash
cp .env.example .env        # fill in AWS, Supabase, Google, Qdrant…
docker compose up --build   # FastAPI :8000, Redis :6379, Qdrant :6333
curl http://localhost:8000/healthz
```

### Manual

```bash
pip install -r requirements.txt
cp .env.example .env
# Redis + Qdrant must already be running locally
uvicorn app.main:app --reload --port 8000
```

### Smoke test the agent

```bash
curl -X POST http://localhost:8000/v1/process \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer <supabase-user-jwt>" \
  -d @tests/dummy_packets/istanbul_hagia_sophia.json
```

### Mandatory verification

After **any** change, run:

```bash
bash scripts/verify.sh
```

Fix all failures before declaring done. See [`TESTING.md`](TESTING.md) for the mock strategy and rules (`MEMORY_ENABLED=false` in unit tests, never hit live Qdrant, use the fakes in `conftest.py`).

---

## Environment variables

Required at minimum (see `.env.example` for the full template):

```
AWS_ACCESS_KEY_ID                  IAM user with Bedrock access
AWS_SECRET_ACCESS_KEY
AWS_REGION                         e.g. eu-west-1 (must have Claude + Titan model access)
BEDROCK_AGENT_MODEL_SONNET         us.anthropic.claude-sonnet-4-5-20250929-v1:0
BEDROCK_AGENT_MODEL_HAIKU          us.anthropic.claude-haiku-4-5-20251001-v1:0
BEDROCK_EMBED_MODEL                amazon.titan-embed-text-v2:0
BEDROCK_EMBED_DIMENSIONS           512  (must match Qdrant collection size)
SUPABASE_URL
SUPABASE_SERVICE_KEY               service-role key (server-side only)
SUPABASE_JWT_SECRET                used by the auth middleware
REDIS_URL                          redis://localhost:6379/0
GOOGLE_PLACES_API_KEY              Places (New) enabled
GOOGLE_ROUTES_API_KEY              Routes API enabled (can be the same key)
QDRANT_URL                         http://qdrant:6333 in Docker / http://localhost:6333 locally
QDRANT_API_KEY                     optional, only if Qdrant is auth-gated
MEMORY_ENABLED                     true for prod/dev — false for unit tests
API_KEY                            optional shared secret used by the mobile client X-API-Key header
ENVIRONMENT                        dev | prod (controls CORS strictness)
BACKEND_PUBLIC_DOMAIN              required when ENVIRONMENT != dev
```

**One-time prerequisite:** request model access in AWS Console → Bedrock → *Model access* for Claude Sonnet 4.5, Claude Haiku 4.5, and Amazon Titan Text Embeddings V2. `us-east-1` and `us-west-2` have all three GA.

---

## Operational notes

- **Session lock.** A Redis key `lock:session:{session_id}` is held for 30 s while a `/v1/process` request runs. Concurrent requests for the same session return `503 Retry-After: 1`; the client retries.
- **Payload caps.** 100 KB body, 50 history turns (trimmed to last 20), 2000 chars of input text. Excess is silently truncated with a warning log.
- **Background work.** After each response, a `BackgroundTask` persists the conversation turn to Supabase, pre-caches any mentioned places, lazily extracts user preferences, and (when `MEMORY_ENABLED`) writes a 600-char session summary to Qdrant for future memory recall.
- **CORS.** Wildcard in `dev`; restricted to `https://${BACKEND_PUBLIC_DOMAIN}` (+ localhost) otherwise.
- **Health.** `GET /healthz` returns `{status, version}` where `version` is the short git SHA computed at startup.

---

## Full-stack documentation

This repository is **only the backend**. The Flutter mobile client lives one level up at `../` and is documented in [`../README.md`](../README.md). Cross-cutting docs:

| File | Audience | Contents |
|---|---|---|
| [`CLAUDE.md`](CLAUDE.md) | **Every new coding agent — read first** | Whole-project context: mobile + backend + TTS, rules, anti-patterns, hard constraints |
| [`CONTEXT_PACKET.md`](CONTEXT_PACKET.md) | Mobile + backend teams | Inbound JSON schema (the contract). Stays in sync with `app/models/context_packet.py`. |
| [`SYSTEM_PROMPTS.md`](SYSTEM_PROMPTS.md) | Backend | Per-mode Claude system prompts and mode-switching logic |
| [`PLAN.md`](PLAN.md) | Backend | Roadmap, open sprints, database schema notes |
| [`IMPLEMENTATION.md`](IMPLEMENTATION.md) | Backend | Sprint-by-sprint prompts for guided rollouts |
| [`TESTING.md`](TESTING.md) | Backend | Mock strategy and the `verify.sh` protocol |
| [`../docs/TTS_PIPELINE.md`](../docs/TTS_PIPELINE.md) | Mobile + anyone touching speech | The Flutter Gemini 3.1 Flash TTS pipeline end-to-end |
