from typing import Optional

from fastapi import APIRouter, Depends
from pydantic import BaseModel

from ..core import crypto
from ..core.auth_deps import get_current_user_id
from ..db import get_service_client

router = APIRouter(prefix="/auth", tags=["auth"])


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
