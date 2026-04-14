"""
Shared FastAPI dependencies: rate limiter and API key authentication.
"""
from fastapi import Header, HTTPException, Request
from slowapi import Limiter
from slowapi.util import get_remote_address

from app.config import get_settings


async def _user_id_key(request: Request) -> str:
    """Rate-limit key: user_id from the request body, falling back to client IP."""
    try:
        body = await request.json()
        user_id = body.get("user_id", "")
        if user_id:
            return str(user_id)
    except Exception:
        pass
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
