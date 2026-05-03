"""
Shared FastAPI dependencies: rate limiter and API key authentication.
"""
from fastapi import Header, HTTPException, Request
from slowapi import Limiter
from slowapi.util import get_remote_address

from app.config import get_settings


def _user_id_key(request: Request) -> str:
    """Rate-limit key: JWT-verified user_id from request.state, falling back to client IP.

    request.state.user_id is set by require_supabase_user before the route handler is
    invoked. Must be synchronous — slowapi calls key_func without await.
    """
    uid = getattr(request.state, "user_id", None)
    if uid:
        return str(uid)
    return get_remote_address(request)


limiter: Limiter = Limiter(key_func=_user_id_key)


async def verify_api_key(
    x_api_key: str = Header(default="", alias="X-API-Key"),
) -> None:
    """
    Validate the X-API-Key header.

    If no API_KEY is configured (empty string in settings), all requests are
    allowed — this covers local dev and test environments where no key is set.
    """
    settings = get_settings()
    if not settings.API_KEY:
        return  # dev / test mode — no key required
    if x_api_key != settings.API_KEY:
        raise HTTPException(
            status_code=401,
            detail={"error": "unauthorized", "message": "Invalid or missing API key"},
        )
