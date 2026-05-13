"""
Supabase JWT authentication dependency — migration-mode implementation.

Priority order for a request:
  1. Authorization: Bearer <supabase-jwt>  →  verify and extract user_id from sub claim
     • ES256 tokens (new Supabase projects)    → verified via JWKS endpoint
     • HS256 tokens (legacy Supabase projects) → verified via SUPABASE_JWT_SECRET
  2. X-API-Key: <key>                       →  legacy fallback, accepted with a deprecation warning
  3. Neither, and no secrets configured     →  dev/test mode, allow with user_id = "dev-user"
  4. Neither, secrets ARE configured        →  reject 401

This is step 1 of the migration plan (DEPLOYMENT_CONTEXT.md §4).
Once all Flutter clients send JWTs, delete the API-key path and set this
dependency to require the bearer token unconditionally.
"""
from __future__ import annotations

import base64
import json

import jwt
from jwt import PyJWKClient
from fastapi import HTTPException, Request

from app.config import get_settings
from app.utils import logging as log

# Module-level JWKS client — fetches public keys once then caches them.
_jwks_client: PyJWKClient | None = None


def _get_jwks_client(supabase_url: str) -> PyJWKClient:
    global _jwks_client
    if _jwks_client is None:
        _jwks_client = PyJWKClient(
            f"{supabase_url}/auth/v1/.well-known/jwks.json",
            cache_jwk_set=True,
            cache_keys=True,
        )
    return _jwks_client


def _token_alg(token: str) -> str:
    """Read the alg claim from the JWT header without verifying the signature."""
    try:
        header_b64 = token.split(".")[0]
        padding = (4 - len(header_b64) % 4) % 4
        header = json.loads(base64.urlsafe_b64decode(header_b64 + "=" * padding))
        return header.get("alg", "HS256")
    except Exception:
        return "HS256"


async def require_supabase_user(request: Request) -> str:
    settings = get_settings()
    auth_header: str = request.headers.get("Authorization", "")
    api_key_header: str = request.headers.get("X-API-Key", "")

    # ── Path 1: Supabase JWT ───────────────────────────────────────────────────
    if auth_header.startswith("Bearer "):
        token = auth_header.split(" ", 1)[1]
        alg = _token_alg(token)
        try:
            if alg == "ES256":
                # New Supabase projects sign with ES256 — verify via JWKS public key.
                if not settings.SUPABASE_URL:
                    raise HTTPException(
                        status_code=500,
                        detail={"error": "misconfigured", "message": "SUPABASE_URL is not set"},
                    )
                jwks = _get_jwks_client(settings.SUPABASE_URL)
                signing_key = jwks.get_signing_key_from_jwt(token)
                payload = jwt.decode(
                    token,
                    signing_key.key,
                    algorithms=["ES256"],
                    audience="authenticated",
                    leeway=30,
                )
            else:
                # Legacy HS256 — verify with shared secret.
                secret = settings.SUPABASE_JWT_SECRET
                if not secret:
                    raise HTTPException(
                        status_code=500,
                        detail={"error": "misconfigured", "message": "SUPABASE_JWT_SECRET is not set"},
                    )
                payload = jwt.decode(
                    token,
                    secret,
                    algorithms=["HS256"],
                    audience="authenticated",
                    leeway=30,
                )
        except HTTPException:
            raise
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
        except Exception as exc:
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
            request.state.user_id = "dev-user"
            return "dev-user"
        if api_key_header == expected:
            log.API.warning("[AUTH] X-API-Key accepted — migrate Flutter client to Supabase JWT bearer token")
            # Phase D — do NOT trust body.user_id under the legacy API-key path.
            # The shared key authenticates the caller as "the app", not as any
            # particular human; per-user binding must come from the JWT path.
            # We still peek at body.user_id for visibility but never use it.
            try:
                body = await request.json()
                claimed = body.get("user_id")
                if claimed:
                    log.API.info(
                        f"[AUTH] API-key path: ignoring body user_id={claimed!r}; using static api-key-user"
                    )
            except Exception:
                pass
            request.state.user_id = "api-key-user"
            return "api-key-user"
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
