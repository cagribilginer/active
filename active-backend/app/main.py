from contextlib import asynccontextmanager
from typing import AsyncGenerator

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from slowapi.errors import RateLimitExceeded

from app.agent.runner import AgentRunner
from app.api.dependencies import limiter
from app.api.v1.routes import router
from app.config import get_settings
from app.services.gemini_client import GeminiClient
from app.services.redis_client import RedisClient
from app.services.supabase_client import SupabaseClient
from app.tools.context_rules import ContextRulesTool
from app.tools.places import PlacesTool, SearchNearbyPlacesTool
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

    # ── Tools ──────────────────────────────────────────────────────────────────
    context_rules_tool = ContextRulesTool()
    places_tool = PlacesTool(redis, settings.GOOGLE_PLACES_API_KEY)
    search_nearby_tool = SearchNearbyPlacesTool(redis, settings.GOOGLE_PLACES_API_KEY)
    user_profile_tool = UserProfileTool(supabase)
    update_profile_tool = UpdateUserProfileTool(supabase)

    tools = {
        context_rules_tool.name: context_rules_tool,
        places_tool.name: places_tool,
        search_nearby_tool.name: search_nearby_tool,
        user_profile_tool.name: user_profile_tool,
        update_profile_tool.name: update_profile_tool,
    }
    app.state.tools = tools

    # ── Gemini ─────────────────────────────────────────────────────────────────
    gemini = GeminiClient(settings.GEMINI_API_KEY)
    tool_declarations = [t.to_gemini_declaration() for t in tools.values()]
    gemini.setup(tool_declarations)
    app.state.gemini = gemini
    log.API.info("Gemini client initialised")

    # ── Agent Runner ───────────────────────────────────────────────────────────
    agent_runner = AgentRunner(gemini, tools)
    app.state.agent_runner = agent_runner

    # ── Rate Limiter ───────────────────────────────────────────────────────────
    app.state.limiter = limiter
    log.API.info("AgentRunner ready — startup complete")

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


app = FastAPI(
    title="A.C.T.I.V.E. Backend",
    version="0.1.0",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

register_exception_handlers(app)
app.add_exception_handler(RateLimitExceeded, _rate_limit_handler)  # type: ignore[arg-type]

app.include_router(router, prefix="/v1")
