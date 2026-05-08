# CLAUDE.md — A.C.T.I.V.E. Backend

> Read this file before touching any code in this repository.

## What Is This Project

A.C.T.I.V.E. (Adaptive Context-aware Travel Intelligent Virtual Explorer) is an AR-powered travel companion app for solo urban travelers. The backend receives a JSON Context Packet from a Flutter mobile client, routes it through a LangGraph Supervisor to specialized Claude agents (via AWS Bedrock), and returns a structured JSON response containing reply text, TTS metadata, and AR overlay instructions.

The pipeline uses a **LangGraph Supervisor pattern** with four conversational Claude agents (CompanionAgent on Sonnet, InfoAgent + MonitorAgent + SafetyNode on Haiku), a rule-based supervisor classifier, a SafetyAgent service for route/location safety (integrated into the graph via SafetyNode), and a Qdrant-backed semantic memory system using Amazon Titan embeddings. This repository contains **only the backend pipeline** — the mobile client is a separate codebase maintained by a separate team.

## Tech Stack

| Layer | Technology |
|---|---|
| API Framework | FastAPI (Python 3.11+) |
| LLM Conversation (CompanionAgent) | Anthropic Claude Sonnet 4.5 via AWS Bedrock |
| LLM Routing / Info / Monitor | Anthropic Claude Haiku 4.5 via AWS Bedrock |
| Embeddings | Amazon Titan Text Embeddings V2 (`amazon.titan-embed-text-v2:0`, 512 dims) |
| Multi-Agent Orchestration | LangGraph |
| Database | Supabase (PostgreSQL) |
| Cache | Redis |
| Vector Memory | Qdrant (self-hosted, `qdrant/qdrant` Docker image) |
| External APIs | Google Places API (New) |
| Containerization | Docker Compose (FastAPI + Redis + Qdrant) |

## Architecture: LangGraph Supervisor Pattern

```
Context Packet → LangGraph Supervisor (rule-based classifier — no LLM call)
                     ├── CompanionAgent  (Claude Sonnet + all tools + Qdrant memory injection)
                     ├── InfoAgent       (Claude Haiku + PlacesTool + SearchNearbyPlacesTool)
                     ├── MonitorAgent    (Claude Haiku + ContextRulesTool + UserProfileTool)
                     └── SafetyNode      (Claude Haiku + ContextRulesTool + UserProfileTool + SafetyAgent)
                 → Structured Response + AR Overlays

Safety (service layer, also integrated into LangGraph via SafetyNode):
  app/services/safety/safety_agent.py  — route safety scoring + location safety alerts
```

Model tier is selected per-call via `model_tier: Literal["fast", "quality"]` on `BedrockClient`. `"fast"` → Haiku, `"quality"` → Sonnet. Info/Monitor/Safety use `"fast"` with reduced `max_tokens` (512 for Info+Safety, 256 for Monitor); Companion passes `"quality"` with the default 1024. The supervisor makes no LLM call — routing is handled by `app/agent/mode_classifier.py` (pure Python, instant).

**Conflict prevention:** Redis session lock `lock:session:{session_id}` in the FastAPI route. One active request per session at a time. Monitor (`auto` modality) packets that arrive during an active companion request receive `503 Retry-After: 1`. The mobile client retries.

**Memory flow:** After each response, a `BackgroundTask` stores a session summary in Qdrant. At request time for CompanionAgent, the top-3 semantically similar past sessions are retrieved and injected into the system prompt.

## Project Structure

```
active-backend/
├── app/
│   ├── main.py                 # FastAPI app, lifespan, CORS
│   ├── config.py               # Settings via pydantic-settings (reads .env)
│   ├── api/
│   │   └── v1/
│   │       └── routes.py       # POST /v1/process — LangGraph graph invocation
│   ├── agent/
│   │   ├── runner.py           # TTS cleaner, AR overlay extractor (utility functions)
│   │   ├── prompts.py          # System prompt templates (informational / companion / monitor)
│   │   ├── mode_classifier.py  # Rule-based mode classifier (used in standalone contexts)
│   │   ├── graph.py            # LangGraph StateGraph definition + compiled active_graph
│   │   └── nodes/
│   │       ├── supervisor.py   # Supervisor node — rule-based routing via mode_classifier.py
│   │       ├── companion.py    # CompanionAgent — all tools + memory injection
│   │       ├── info.py         # InfoAgent — PlacesTool + SearchNearbyPlacesTool only
│   │       ├── monitor.py      # MonitorAgent — ContextRulesTool + UserProfileTool only
│   │       └── safety.py       # SafetyNode — ContextRulesTool + UserProfileTool + SafetyAgent
│   ├── tools/
│   │   ├── base.py             # Abstract tool interface
│   │   ├── places.py           # Google Places API (get_place_details + search_nearby_places)
│   │   ├── user_profile.py     # Read/upsert user preferences from Supabase
│   │   └── context_rules.py    # Evaluates fatigue, safety, time-of-day signals
│   ├── models/
│   │   ├── context_packet.py   # Pydantic model for incoming Context Packet
│   │   ├── agent_response.py   # Pydantic model for outgoing JSON response
│   │   └── db_models.py        # Supabase table schemas (chat_history, user_profiles)
│   ├── services/
│   │   ├── supabase_client.py  # Supabase connection and helpers
│   │   ├── redis_client.py     # Redis connection, cache helpers, session lock
│   │   ├── bedrock_client.py   # AWS Bedrock wrapper — Claude Haiku/Sonnet, tool loop, JSON
│   │   ├── memory_service.py   # Qdrant + Titan embed (MEMORY_ENABLED flag)
│   │   └── safety/
│   │       └── safety_agent.py   # Route safety scoring + location safety alerts
│   └── utils/
│       ├── logging.py          # Tagged logger ([AGENT], [TOOLS], [API])
│       └── errors.py           # Custom exception classes + handlers
├── tests/
│   ├── dummy_packets/          # Realistic JSON Context Packets for testing
│   ├── conftest.py             # FakeRedis, FakeSupabase, FakeBedrockClient, FakeMemoryService
│   ├── test_agent.py
│   ├── test_graph.py           # LangGraph routing and node tests
│   ├── test_memory_service.py  # MemoryService tests (mocked Qdrant)
│   ├── test_tools.py
│   └── test_routes.py
├── .env.example
├── docker-compose.yml
├── Dockerfile
├── requirements.txt
├── CLAUDE.md                   # ← You are here
├── PLAN.md                     # Remaining feature sprints (P3–P7)
├── CONTEXT_PACKET.md
└── SYSTEM_PROMPTS.md
```

## Coding Conventions

1. **Type everything.** All function signatures must have type hints. All request/response bodies use Pydantic v2 models defined in `app/models/`. No raw dicts crossing module boundaries.
2. **Async by default.** Every route handler and every I/O-bound function (Bedrock calls, Supabase queries, Redis ops, HTTP requests, Qdrant queries) must be `async def`. The `anthropic[bedrock]` SDK is natively async; `boto3` (used for Titan) is sync and must be wrapped in `asyncio.to_thread`.
3. **Tagged logging.** Use the shared logger from `app/utils/logging.py`. Tags: `[API]`, `[AGENT]`, `[TOOLS]`, `[CACHE]`, `[DB]`.
4. **No cross-layer imports.** `tools/` never imports from `api/`. `models/` never imports from `agent/`. Dependencies flow inward: `api → agent → tools → services → models`. `MemoryService` must not be imported by any tool — only by nodes and route handlers.
5. **Config via environment.** All secrets and config values live in `.env` and are accessed through `app/config.py`. Never hardcode API keys, URLs, or credentials anywhere.
6. **Errors are explicit.** Raise custom exceptions from `app/utils/errors.py`. FastAPI exception handlers convert them to proper HTTP responses. No bare `except:` blocks.

## Hard Rules — Do Not Violate

- **NO hardcoded secrets.** Not in code, not in comments, not in test files. Use `.env`.
- **NO multi-agent frameworks other than LangGraph.** No CrewAI, AutoGen, Semantic Kernel. One LangGraph graph, multiple specialized nodes.
- **NO direct LangGraph calls outside `app/agent/graph.py`.** Graph wiring lives in that file only.
- **ALL LLM calls use Anthropic Claude via AWS Bedrock only.** Haiku 4.5 for routing/info/monitor, Sonnet 4.5 for companion. Do not introduce OpenAI, Gemini, or any other LLM provider.
- **NO direct Bedrock/Anthropic/boto3 LLM calls outside `bedrock_client.py`.** All LLM interaction goes through the shared client wrapper (`generate_with_tool_loop`, `generate_json`). The only exception is `memory_service.py`, which may call `boto3 bedrock-runtime.invoke_model` for Titan embeddings.
- **NO raw SQL.** Use the Supabase Python client methods.
- **NO modification of `app/models/context_packet.py` without updating `CONTEXT_PACKET.md`** and vice versa. These must stay in sync — the mobile team depends on this contract.
- **NO blocking I/O.** If you find yourself using `requests` instead of `httpx`, or `time.sleep()` in async code, stop and refactor.
- **`MEMORY_ENABLED` must be `false` in unit tests.** Never hit a live Qdrant instance in `pytest` runs. Use `FakeMemoryService` from `conftest.py` for integration tests.
- **`MemoryService` must not be imported by any tool.** Only nodes (`app/agent/nodes/`) and route handlers may import it.

## Read-Only / Off-Limits

- `CONTEXT_PACKET.md` — Schema contract with the mobile team. Propose changes via discussion, do not edit unilaterally.
- `tests/dummy_packets/` — Shared test fixtures. Add new ones, but do not modify existing packets without a reason.

## Running Locally

```bash
# 1. Copy env template and fill in your keys
cp .env.example .env

# 2. Start Redis + FastAPI + Qdrant
docker compose up --build

# 3. Or run without Docker (Redis + Qdrant must be running separately)
pip install -r requirements.txt
uvicorn app.main:app --reload --port 8000

# 4. Test the endpoint
curl -X POST http://localhost:8000/v1/process \
  -H "Content-Type: application/json" \
  -d @tests/dummy_packets/istanbul_hagia_sophia.json
```

## Environment Variables Required

```
AWS_ACCESS_KEY_ID=               # IAM user with Bedrock access
AWS_SECRET_ACCESS_KEY=           #
AWS_REGION=                      # e.g. us-east-1 (must have Claude + Titan model access)
BEDROCK_AGENT_MODEL_SONNET=      # e.g. us.anthropic.claude-sonnet-4-5-20250929-v1:0
BEDROCK_AGENT_MODEL_HAIKU=       # e.g. us.anthropic.claude-haiku-4-5-20251001-v1:0
BEDROCK_EMBED_MODEL=             # e.g. amazon.titan-embed-text-v2:0
BEDROCK_EMBED_DIMENSIONS=        # 512 (match Qdrant collection size)
SUPABASE_URL=                    # Supabase project URL
SUPABASE_SERVICE_KEY=            # Supabase service role key
REDIS_URL=                       # redis://localhost:6379/0 for local dev
GOOGLE_PLACES_API_KEY=           # Google Cloud API key with Places API enabled
QDRANT_URL=                      # http://qdrant:6333 for Docker; http://localhost:6333 for local dev
MEMORY_ENABLED=                  # true for prod/dev; false for unit tests (default)
```

**Prerequisite:** Before first run, request model access in AWS Console → Bedrock → Model access for Claude Sonnet 4.5, Claude Haiku 4.5, and Amazon Titan Text Embeddings V2. `us-east-1` and `us-west-2` have all three GA.

## Verification — MANDATORY

After completing **any** task in this codebase, run:

```bash
bash scripts/verify.sh
```

Fix all failures before reporting done. See `TESTING.md` for the full protocol, test writing rules, and mock strategy. No prompt from `IMPLEMENTATION.md` is complete until `verify.sh` passes clean.
