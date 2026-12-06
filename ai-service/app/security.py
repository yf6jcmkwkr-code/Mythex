from __future__ import annotations

import os
from functools import lru_cache

import jwt
from jwt import PyJWKClient
from fastapi import Header, HTTPException


@lru_cache(maxsize=1)
def _jwks_client() -> PyJWKClient:
    base = os.environ.get("SUPABASE_URL", "").rstrip("/")
    if not base:
        raise RuntimeError("SUPABASE_URL is required; refusing unauthenticated access.")
    return PyJWKClient(f"{base}/auth/v1/.well-known/jwks.json")


def authenticated_user(authorization: str | None = Header(default=None)) -> str:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Bearer token required")
    token = authorization[7:].strip()
    try:
        signing_key = _jwks_client().get_signing_key_from_jwt(token)
        issuer = os.environ["SUPABASE_URL"].rstrip("/") + "/auth/v1"
        claims = jwt.decode(
            token,
            signing_key.key,
            algorithms=["ES256", "RS256"],
            audience="authenticated",
            issuer=issuer,
            options={"require": ["sub", "exp", "iss", "aud"]},
        )
        subject = claims.get("sub")
        if not isinstance(subject, str) or not subject:
            raise ValueError("Missing subject")
        return subject
    except Exception as exc:
        raise HTTPException(status_code=401, detail="Invalid or expired access token") from exc
