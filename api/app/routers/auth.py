from typing import Optional

import jwt
from fastapi import APIRouter, Depends, Header, HTTPException
from pydantic import BaseModel

from ..config import get_settings
from ..core import crypto
from ..db import get_service_client

router = APIRouter(prefix="/auth", tags=["auth"])


async def get_current_user_id(authorization: str = Header(...)) -> str:
    if not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing bearer token")
    token = authorization[len("Bearer "):]
    settings = get_settings()
    try:
        payload = jwt.decode(
            token,
            settings.supabase_jwt_secret,
            algorithms=["HS256"],
            audience="authenticated",
        )
    except jwt.PyJWTError as exc:
        raise HTTPException(status_code=401, detail="Invalid token") from exc
    user_id = payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=401, detail="Token missing subject")
    return user_id


class ProvisionRequest(BaseModel):
    country_code: Optional[str] = None


class ProvisionResponse(BaseModel):
    provisioned: bool


@router.post("/provision", response_model=ProvisionResponse)
async def provision(body: ProvisionRequest, user_id: str = Depends(get_current_user_id)):
    """Idempotent: called by the app right after sign-up/sign-in. Ensures a
    user_keys row exists (profiles row is already created by the auth.users
    trigger) and backfills country_code from device locale if not yet set."""
    client = get_service_client()

    existing = client.table("user_keys").select("user_id").eq("user_id", user_id).execute()
    if not existing.data:
        dek = crypto.generate_dek()
        wrapped = crypto.wrap_dek(dek)
        client.table("user_keys").insert(
            {"user_id": user_id, "wrapped_dek": crypto.to_bytea_literal(wrapped)}
        ).execute()

    if body.country_code:
        profile = client.table("profiles").select("country_code").eq("id", user_id).execute()
        if profile.data and not profile.data[0].get("country_code"):
            client.table("profiles").update({"country_code": body.country_code}).eq(
                "id", user_id
            ).execute()

    return ProvisionResponse(provisioned=True)
