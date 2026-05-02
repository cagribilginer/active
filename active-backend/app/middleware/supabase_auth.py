"""
Supabase JWT authentication dependency — migration-mode implementation.

Priority order for a request:
  1. Authorization: Bearer <supabase-jwt>  →  verify and extract user_id from sub claim
  2. X-API-Key: <key>                       →  legacy fallback, accepted with a deprecation warning
  3. Neither, and no secrets configured     →  dev/test mode, allow with user_id = "dev-user"
  4. Neither, secrets ARE configured        →  reject 401

This is step 1 of the migration plan (DEPLOYMENT_CONTEXT.md §4).
Once all Flutter clients send JWTs, delete the API-key path and set this
dependency to require the bearer token unconditionally.
"""
from __future__ import annotations

import jwt
from fastapi import HTTPException, Request

from app.config import get_settings
from app.utils import logging as log


async def require_supabase_user(request: Request) -> str:
    settings = get_settings()
    auth_header: str = request.headers.get("Authorization", "")
    api_key_header: str = request.headers.get("X-API-Key", "")

    # ── Path 1: Supabase JWT ───────────────────────────────────────────────────
    if auth_header.startswith("Bearer "):
        token = auth_header.split(" ", 1)[1]
        secret = settings.SUPABASE_JWT_SECRET
        if not secret:
            raise HTTPException(
                status_code=500,
                detail={"error": "misconfigured", "message": "SUPABASE_JWT_SECRET is not set"},
            )
        try:
            payload = jwt.decode(
                token,
                secret,
                algorithms=["HS256"],
                audience="authenticated",
                leeway=30,  # tolerate 30 s of clock skew
            )
        except jwt.ExpiredSignatureError:
            raise HTTPException(
                status_code=401,
                detail={"error": "token_expired", "message": "JWT has expired"},
            )
        except jwt.InvalidAudienceError:
            raise HTTPException(
                status_code=401,
                detail={"error": "invalid_token", "message": "JWT audience does not match 'authenticated'"},
            )
        except jwt.PyJWTError as exc:
            raise HTTPException(
                status_code=401,
                detail={"error": "invalid_token", "message": f"JWT validation failed: {exc}"},
            )

        user_id: str = payload.get("sub", "")
        if not user_id:
            raise HTTPException(
                status_code=401,
                detail={"error": "invalid_token", "message": "JWT missing sub claim"},
            )
        request.state.user_id = user_id
        return user_id

    # ── Path 2: legacy X-API-Key (migration fallback) ─────────────────────────
    if api_key_header:
        expected = settings.API_KEY
        if not expected:
            # Dev mode: no key configured — treat as anonymous dev request
            request.state.user_id = "dev-user"
            return "dev-user"
        if api_key_header == expected:
            log.API.warning("[AUTH] X-API-Key accepted — migrate Flutter client to Supabase JWT bearer token")
            # user_id is not cryptographically verified here; read from body as a best-effort.
            try:
                body = await request.json()
                uid = str(body.get("user_id", "api-key-user"))
            except Exception:
                uid = "api-key-user"
            request.state.user_id = uid
            return uid
        raise HTTPException(
            status_code=401,
            detail={"error": "unauthorized", "message": "Invalid API key"},
        )

    # ── Path 3: dev/test mode — no secrets configured at all ──────────────────
    if not settings.SUPABASE_JWT_SECRET and not settings.API_KEY:
        request.state.user_id = "dev-user"
        return "dev-user"

    # ── Path 4: credentials expected but none provided ─────────────────────────
    raise HTTPException(
        status_code=401,
        detail={"error": "unauthorized", "message": "Authorization required (Bearer token or X-API-Key)"},
    )
