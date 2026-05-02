# Deployment Context — Project-Specific Reality

> Read `SPEC.md` for the generic deployment plan. **This doc overrides it** wherever the project's actual setup differs from the generic plan. When in doubt, this doc wins.

---

## 1. The two `.env` files (this is the reality, not a bug)

The repo has **two** `.env` files, and that's correct — they serve different processes:

### `<repo-root>/.env` — for the Flutter client

Used at **Flutter build time** (via `--dart-define` or `flutter_dotenv`). These keys ship inside the mobile app binary. Never read by the backend.

```
GOOGLE_MAPS_IOS_API_KEY     # Maps SDK in the iOS app
SUPABASE_ANON_KEY           # Public key, client-side Supabase
BASE_URL                    # Backend URL (e.g. https://api.<duckdns>.org)
TTS_GEMINI_API_KEY          # Gemini TTS, called from device
GOOGLE_CLOUD_STT_API_KEY    # Speech-to-text, called from device
GEMINI_API_KEY              # General Gemini, client-side
AR_GEOSPATIAL_API_KEY       # AR Geospatial in the app
STADIA_MAPS_API_KEY         # Map tiles
```

### `<repo-root>/active-backend/.env` — for the backend

Used at **runtime by the FastAPI process** (and the production container). These keys must NOT ship in the mobile app.

```
AWS_*                       # Bedrock auth — see §3 below; mostly empty in prod
BEDROCK_*                   # Model IDs and dimensions
SUPABASE_URL                # Service-role Supabase access
SUPABASE_SERVICE_KEY
SUPABASE_JWT_SECRET         # NEW — needed for JWT verification (see §4)
REDIS_URL
GOOGLE_PLACES_API_KEY       # Server-side Google Places (different from client Maps key)
API_KEY                     # Static client→backend key (legacy; see §4)
QDRANT_URL                  # Qdrant Cloud URL in prod (see §6)
QDRANT_API_KEY              # NEW — Qdrant Cloud API key (not needed for local Qdrant)
MEMORY_ENABLED              # true in prod, false in tests
```

### Production deployment uses ONLY the backend env

Caddy and the FastAPI container run on EC2 from `active-backend/.env.production`. The Flutter `.env` lives in the developer's repo for builds — it never goes near the EC2 box. Mixing these is a frequent source of confusion; keep them separate.

---

## 2. The two Supabase projects

There were historically two Supabase projects:

- **Old (mine, being discarded)** — chat history + basic profile. Do NOT migrate data; do NOT point production at this.
- **New (friend's, keeping)** — auth + profile + preferences + photos. **All `SUPABASE_*` env vars in production point here.**

Before deploying, double-check that `SUPABASE_URL` in `.env.production` is the friend's project URL, not the old one. A common mistake is leaving the dev URL in place by accident.

---

## 3. AWS credentials in production — there are none

Generic SPEC says "use IAM role." That's correct here:

- `.env.production` should have `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` either **commented out or absent entirely**.
- `AWS_REGION` stays (boto3 needs it to know where to call).
- The EC2 instance has `active-backend-role` attached; boto3 picks up credentials from the instance metadata service automatically.

If you see boto3 calls failing with "Unable to locate credentials" in production, the role wasn't attached — fix it in the EC2 console, not by adding keys.

---

## 4. Authentication: replace allow-list with Supabase JWT

The generic `SPEC.md` §4.3 proposed an `ALLOWED_USER_IDS` allow-list and `X-User-Id` header. **Drop that approach.** The project already has Supabase auth, so use it.

### Current state (legacy)
- Client sends a static `API_KEY` to identify itself as "the app."
- `user_id` is sent in request body or a header (no cryptographic guarantee).
- Anyone with `API_KEY` can claim any `user_id`.

### Target state
- Client signs in through Supabase (existing profile page flow).
- Client sends `Authorization: Bearer <supabase-jwt>` on every backend call.
- Backend middleware verifies the JWT using `SUPABASE_JWT_SECRET` (found in Supabase project settings → API → JWT Secret).
- `user_id` extracted from JWT's `sub` claim, attached to the request state.
- All downstream code reads `request.state.user_id` — no trust in headers or bodies.

### Implementation sketch

```python
# active/middleware/supabase_auth.py
import jwt
from fastapi import HTTPException, Request

SUPABASE_JWT_SECRET = os.environ["SUPABASE_JWT_SECRET"]

async def require_supabase_user(request: Request):
    auth = request.headers.get("Authorization", "")
    if not auth.startswith("Bearer "):
        raise HTTPException(401, "missing bearer token")
    token = auth.split(" ", 1)[1]
    try:
        payload = jwt.decode(
            token, SUPABASE_JWT_SECRET,
            algorithms=["HS256"], audience="authenticated"
        )
    except jwt.PyJWTError as e:
        raise HTTPException(401, f"invalid token: {e}")
    request.state.user_id = payload["sub"]
    return payload["sub"]
```

Mount as a dependency on every protected route. `/healthz` stays unprotected.

### Restricting to study participants

If the study needs to gate to specific participants, do it via a column in the friend's Supabase `profiles` table:

```sql
-- Run in friend's Supabase SQL editor
ALTER TABLE profiles ADD COLUMN study_participant boolean DEFAULT false;
-- Then mark each participant's row to true after consent.
```

Backend middleware after JWT verification: query `profiles` for the user_id, reject if `study_participant` is false. One source of truth. No env var to update mid-study.

### Migration plan

The legacy `API_KEY` flow can stay alive briefly during cutover:
1. Add JWT middleware as **optional** (verify if header present, else fall back to API_KEY).
2. Update Flutter to send the JWT.
3. Verify all clients are sending JWTs (check logs).
4. Make JWT middleware **required** (reject requests without it).
5. Remove `API_KEY` from env and code.

---

## 5. Per-user data isolation in Qdrant

Qdrant is a vector DB, not a graph DB. There is no "memory graph per user" — there is filtered access to a single collection.

### Pattern
- One collection: `user_memories` (or whatever the existing code uses).
- Every point's payload includes `user_id`.
- Every search/upsert applies a `user_id` filter:

```python
from qdrant_client.http.models import Filter, FieldCondition, MatchValue

filter_ = Filter(must=[FieldCondition(key="user_id", match=MatchValue(value=user_id))])
results = qdrant.search(
    collection_name="user_memories",
    query_vector=embedding,
    query_filter=filter_,
    limit=10,
)
```

### Discipline
The filter is the only thing keeping users separate. **Every** read and write applies it. Centralize this in a `MemoryRepository` class so individual handlers can't forget.

### Qdrant Cloud free tier
1 GB RAM + 4 GB disk handles the user study comfortably. The cluster URL goes in `QDRANT_URL`, the API key goes in `QDRANT_API_KEY`. Local dev still uses `http://qdrant:6333` with no API key (Docker Compose service).

---

## 6. Redis: in-cluster or external?

The dev compose file probably runs Redis as a Docker service (`redis://redis:6379/0` or `redis://localhost:6379/0`). Two production options:

- **Option A (recommended for v1):** Add Redis to `docker-compose.prod.yml` as a service. Free, works, persists to a Docker volume on EC2. `REDIS_URL=redis://redis:6379/0` in `.env.production`.
- **Option B:** Use a managed Redis (Upstash free tier, AWS ElastiCache). Better durability but adds a dependency. Skip for v1.

Pick A unless there's a strong reason otherwise.

---

## 7. Compose file selection (the actual mechanism)

There is no automatic detection. You explicitly tell Docker Compose which file to use:

```bash
# Local dev (uses docker-compose.yml + active-backend/.env)
docker compose up -d

# Production on EC2 (uses docker-compose.prod.yml + active-backend/.env.production)
docker compose -f docker-compose.prod.yml up -d
```

The deploy script (`infra/deploy.sh`) always passes `-f docker-compose.prod.yml`. The dev workflow doesn't.

`.env.production` lives at `active-backend/.env.production` on the EC2 box only. It's never committed (in `.gitignore`). What IS committed is `active-backend/.env.production.example` — a template with empty values and inline comments.

---

## 8. Concrete file checklist after this phase is done

When the deployment branch is ready, the repo should have:

```
<repo-root>/
├── CLAUDE.md
├── docker-compose.yml                 # dev (existing)
├── docker-compose.prod.yml            # NEW — prod
├── Caddyfile                          # NEW — TLS + reverse proxy
├── infra/
│   ├── deploy.sh                      # NEW — runs on EC2
│   └── iam-todo.md                    # NEW — IAM tightening reminder
├── docs/ops/                          # already present
├── .env.example                       # NEW or updated — Flutter side
├── .gitignore                         # MUST contain: .env.production
└── active-backend/
    ├── .env                           # existing dev
    ├── .env.production.example        # NEW — committed template
    ├── .env.production                # NEW — only on EC2, NEVER committed
    └── active/middleware/
        ├── supabase_auth.py           # NEW
        └── rate_limit.py              # NEW
```

---

## 9. What changes in the Flutter app

Two changes for production:

1. **`BASE_URL` in root `.env`** points to the production backend URL (the Duck DNS domain, HTTPS).
2. **JWT bearer token** included on every backend call. The Supabase client gives you the access token after signin:
   ```dart
   final token = Supabase.instance.client.auth.currentSession?.accessToken;
   final response = await http.post(
     Uri.parse('${Env.backendUrl}/agents/chat'),
     headers: {
       'Authorization': 'Bearer $token',
       'Content-Type': 'application/json',
     },
     body: jsonEncode(payload),
   );
   ```

Existing `API_KEY` header can stay during migration (§4).

---

## 10. Things NOT to do (common mistakes)

- ❌ Putting `AWS_ACCESS_KEY_ID` in `.env.production`. The IAM role is the credential.
- ❌ Pointing `SUPABASE_URL` in production at the old (mine) project.
- ❌ Creating one Qdrant collection per user. One collection, filter by `user_id`.
- ❌ Committing `.env.production`. Even once. Even with empty values "for now."
- ❌ Mixing the Flutter `.env` and backend `.env`. They're for different processes.
- ❌ Hardcoding the EC2 IP anywhere in the Flutter app. Use the Duck DNS domain.
- ❌ Trusting `user_id` from request body or header. Extract from validated JWT only.
