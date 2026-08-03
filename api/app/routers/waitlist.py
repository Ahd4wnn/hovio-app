"""Therapist waitlist (§9). Insert-and-select-own-rows only — no update, no
delete, and rows survive account deletion by design (see routers/account.py)."""

from typing import Optional

from fastapi import APIRouter, Depends
from pydantic import BaseModel

from ..core.auth_deps import get_current_user_id
from ..db import get_service_client

router = APIRouter(prefix="/waitlist", tags=["waitlist"])


class WaitlistRequest(BaseModel):
    country_code: Optional[str] = None
    region: Optional[str] = None
    concern_types: Optional[list[str]] = None
    budget_band: Optional[str] = None
    contact_email: Optional[str] = None


class WaitlistResponse(BaseModel):
    id: str
    status: str


@router.post("", response_model=WaitlistResponse)
async def join_waitlist(body: WaitlistRequest, user_id: str = Depends(get_current_user_id)):
    client = get_service_client()
    result = client.table("therapist_waitlist").insert(
        {
            "user_id": user_id,
            "country_code": body.country_code,
            "region": body.region,
            "concern_types": body.concern_types,
            "budget_band": body.budget_band,
            "contact_email": body.contact_email,
        }
    ).execute()
    row = result.data[0]
    return WaitlistResponse(id=row["id"], status=row["status"])
