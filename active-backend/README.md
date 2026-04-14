# A.C.T.I.V.E. Backend

**Adaptive Context-aware Travel Intelligent Virtual Explorer** — the FastAPI backend for an AR-powered solo urban travel companion. It receives a JSON Context Packet from a Flutter mobile client, runs it through a single Gemini-powered agent with tool-calling (Google Places, user profile, context rules), and returns structured JSON containing reply text, TTS metadata, and AR overlay instructions.

## Quick Start

### Docker (recommended)

```bash
cp .env.example .env        # fill in GEMINI_API_KEY, SUPABASE_URL, etc.
docker compose up --build   # starts FastAPI on :8000 and Redis on :6379
curl http://localhost:8000/v1/health
```

### Manual

```bash
pip install -r requirements.txt
cp .env.example .env        # fill in your keys
uvicorn app.main:app --reload --port 8000
```

## Running Tests

No external services needed — all I/O is mocked.

```bash
python -m pytest tests/ -v
```

## Reference Docs

- [CLAUDE.md](CLAUDE.md) — Architecture rules, coding conventions, hard constraints
- [PLAN.md](PLAN.md) — Implementation plan and database schema
- [CONTEXT_PACKET.md](CONTEXT_PACKET.md) — Input JSON schema (contract with mobile team)
- [SYSTEM_PROMPTS.md](SYSTEM_PROMPTS.md) — Gemini system prompt templates and mode switching logic
