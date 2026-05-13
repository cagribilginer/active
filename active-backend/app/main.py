import subprocess
from contextlib import asynccontextmanager
from typing import AsyncGenerator

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from slowapi.errors import RateLimitExceeded

def _compute_version() -> str:
    try:
        return subprocess.check_output(
            ["git", "rev-parse", "--short", "HEAD"],
            stderr=subprocess.DEVNULL,
        ).decode().strip()
    except Exception:
        return "unknown"


_VERSION = _compute_version()


from app.agent.runner import AgentRunner
from app.api.dependencies import limiter
from app.api.v1.monitor_routes import router as monitor_router
from app.api.v1.navigate import router as navigate_router
from app.api.v1.routes import router
from app.config import get_settings
from app.services.bedrock_client import BedrockClient
from app.services.memory_service import MemoryService
from app.services.redis_client import RedisClient
from app.services.supabase_client import SupabaseClient
from app.tools.context_rules import ContextRulesTool
from app.tools.places import PlacesTool, SearchNearbyPlacesTool
from app.tools.routes import GetRouteSummaryTool
from app.tools.user_profile import UpdateUserProfileTool, UserProfileTool
from app.utils import logging as log
from app.utils.errors import register_exception_handlers


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncGenerator[None, None]:
    settings = get_settings()

    # ── Redis ──────────────────────────────────────────────────────────────────
    redis = RedisClient(settings.REDIS_URL)
    await redis.connect()
    app.state.redis = redis
    log.API.info("Redis connected")

    # ── Supabase ───────────────────────────────────────────────────────────────
    supabase = SupabaseClient(settings.SUPABASE_URL, settings.SUPABASE_SERVICE_KEY)
    app.state.supabase = supabase
    log.API.info("Supabase client initialised")

    # ── Bedrock (Claude Haiku + Sonnet) ───────────────────────────────────────
    llm = BedrockClient(
        region=settings.AWS_REGION,
        sonnet_model_id=settings.BEDROCK_AGENT_MODEL_SONNET,
        haiku_model_id=settings.BEDROCK_AGENT_MODEL_HAIKU,
    )
    app.state.llm = llm
    log.API.info(f"Bedrock client initialised (region={settings.AWS_REGION})")

    # ── Safety Agent ─────────────────────────────────────────────────────────
    from app.services.safety.bedrock_reasoner import BedrockSafetyReasoner
    from app.services.safety.safety_agent import SafetyAgent

    safety_reasoner = BedrockSafetyReasoner(bedrock_client=llm)
    safety_agent = SafetyAgent(safety_reasoner=safety_reasoner)
    app.state.safety_agent = safety_agent
    log.API.info("SafetyAgent initialised")

    # ── Tools ──────────────────────────────────────────────────────────────────
    context_rules_tool = ContextRulesTool()
    places_tool = PlacesTool(redis, settings.GOOGLE_PLACES_API_KEY)
    search_nearby_tool = SearchNearbyPlacesTool(redis, settings.GOOGLE_PLACES_API_KEY)
    user_profile_tool = UserProfileTool(supabase, redis)
    update_profile_tool = UpdateUserProfileTool(supabase, redis)
    routes_tool = GetRouteSummaryTool(redis, settings.GOOGLE_ROUTES_API_KEY, safety_agent)

    tools = {
        context_rules_tool.name: context_rules_tool,
        places_tool.name: places_tool,
        search_nearby_tool.name: search_nearby_tool,
        user_profile_tool.name: user_profile_tool,
        update_profile_tool.name: update_profile_tool,
        routes_tool.name: routes_tool,
    }
    app.state.tools = tools
    app.state.routes_api_key = settings.GOOGLE_ROUTES_API_KEY

    tool_declarations = [t.to_tool_schema() for t in tools.values()]
    llm.setup(tool_declarations)

    # ── Agent Runner (kept for backwards-compatible tooling) ──────────────────
    agent_runner = AgentRunner(llm, tools)
    app.state.agent_runner = agent_runner

    # ── Memory Service (Qdrant + Titan embeddings) ────────────────────────────
    memory_service = MemoryService(
        qdrant_url=settings.QDRANT_URL,
        aws_region=settings.AWS_REGION,
        embed_model=settings.BEDROCK_EMBED_MODEL,
        embed_dimensions=settings.BEDROCK_EMBED_DIMENSIONS,
        enabled=settings.MEMORY_ENABLED,
        qdrant_api_key=settings.QDRANT_API_KEY,
    )
    await memory_service.ensure_collection()
    app.state.memory_service = memory_service
    log.API.info(f"MemoryService initialised (enabled={settings.MEMORY_ENABLED})")

    # ── Rate Limiter ───────────────────────────────────────────────────────────
    app.state.limiter = limiter
    log.API.info("LangGraph Supervisor pipeline ready — startup complete")

    yield

    # ── Shutdown ───────────────────────────────────────────────────────────────
    await redis.close()
    log.API.info("Redis connection closed")


async def _rate_limit_handler(request: Request, exc: RateLimitExceeded) -> JSONResponse:
    return JSONResponse(
        status_code=429,
        content={
            "error": "rate_limited",
            "detail": "Maximum 30 requests per minute",
            "retry_after_seconds": 60,
        },
        headers={"Retry-After": "60"},
    )


def _cors_origins(environment: str, domain: str) -> tuple[list[str], bool]:
    """Return (allow_origins, allow_credentials) based on deployment environment.

    Dev / no domain configured → permissive wildcard (credentials disabled since
    browsers reject * + credentials).
    Production → restrict to the public domain only; allow localhost for tooling.
    """
    if environment == "dev" or not domain:
        return ["*"], False
    return [f"https://{domain}", "http://localhost", "http://localhost:8000"], True


_cors_settings = get_settings()
_origins, _credentials = _cors_origins(
    _cors_settings.ENVIRONMENT, _cors_settings.BACKEND_PUBLIC_DOMAIN
)

app = FastAPI(
    title="A.C.T.I.V.E. Backend",
    version="0.1.0",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=_origins,
    allow_credentials=_credentials,
    allow_methods=["*"],
    allow_headers=["*"],
)

register_exception_handlers(app)
app.add_exception_handler(RateLimitExceeded, _rate_limit_handler)  # type: ignore[arg-type]


@app.get("/healthz", include_in_schema=True)
async def healthz() -> dict:
    return {"status": "ok", "version": _VERSION}


app.include_router(router, prefix="/v1")
app.include_router(monitor_router, prefix="/v1")
app.include_router(navigate_router, prefix="/v1")
