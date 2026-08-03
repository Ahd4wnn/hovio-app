"""Shared FastAPI dependency for verifying a Supabase JWT and extracting the
user id. Every authenticated router depends on this — one place to change
how auth works.

Supabase projects created since the JWT Signing Keys rollout issue ES256
tokens verified via JWKS, not the legacy HS256 shared secret. We check the
token's own header and verify accordingly, so this works against either
kind of project without configuration.
"""

from functools import lru_cache

import jwt
from fastapi import Header, HTTPException
from fastapi.concurrency import run_in_threadpool
from jwt import PyJWKClient

from ..config import get_settings


@lru_cache
def _jwks_client() -> PyJWKClient:
    settings = get_settings()
    return PyJWKClient(f"{settings.supabase_url}/auth/v1/.well-known/jwks.json")


async def get_current_user_id(authorization: str = Header(...)) -> str:
    if not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing bearer token")
    token = authorization[len("Bearer "):]
    settings = get_settings()
    try:
        header = jwt.get_unverified_header(token)
        if header.get("alg") == "HS256":
            payload = jwt.decode(
                token,
                settings.supabase_jwt_secret,
                algorithms=["HS256"],
                audience="authenticated",
            )
        else:
            signing_key = await run_in_threadpool(
                _jwks_client().get_signing_key_from_jwt, token
            )
            payload = jwt.decode(
                token,
                signing_key.key,
                algorithms=["ES256", "RS256"],
                audience="authenticated",
            )
    except jwt.PyJWTError as exc:
        raise HTTPException(status_code=401, detail="Invalid token") from exc
    user_id = payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=401, detail="Token missing subject")
    return user_id
