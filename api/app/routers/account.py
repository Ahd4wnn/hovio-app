"""Account screen (§9): profile read/update, and delete-everything via
crypto-shred — drop the wrapped DEK, not the rows. Messages and memories stay
in place but become permanently undecryptable; the waitlist row survives by
design (its user_id is already independent of user_keys).
"""

from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel

from ..core.auth_deps import get_current_user_id
from ..db import get_service_client

router = APIRouter(prefix="/account", tags=["account"])


class ProfileOut(BaseModel):
    id: str
    display_name: Optional[str] = None
    country_code: Optional[str] = None
    default_persona: Optional[str] = None
    onboarding_completed: bool
    concern_types: Optional[list[str]] = None
    # Already present in the row (the handler selects *); declaring it is what
    # stops pydantic dropping it. The profile screen shows the join date.
    created_at: Optional[str] = None


class ProfileUpdate(BaseModel):
    display_name: Optional[str] = None
    country_code: Optional[str] = None
    default_persona: Optional[str] = None
    concern_types: Optional[list[str]] = None
    onboarding_completed: Optional[bool] = None


class DeleteAccountRequest(BaseModel):
    confirm: bool


@router.get("/profile", response_model=ProfileOut)
async def get_profile(user_id: str = Depends(get_current_user_id)):
    client = get_service_client()
    result = client.table("profiles").select("*").eq("id", user_id).execute()
    if not result.data:
        raise HTTPException(status_code=404, detail="Profile not found")
    return ProfileOut(**result.data[0])


@router.patch("/profile", response_model=ProfileOut)
async def update_profile(body: ProfileUpdate, user_id: str = Depends(get_current_user_id)):
    client = get_service_client()
    updates = {k: v for k, v in body.model_dump().items() if v is not None}
    if updates:
        client.table("profiles").update(updates).eq("id", user_id).execute()
    result = client.table("profiles").select("*").eq("id", user_id).execute()
    if not result.data:
        raise HTTPException(status_code=404, detail="Profile not found")
    return ProfileOut(**result.data[0])


@router.delete("")
async def delete_account(body: DeleteAccountRequest, user_id: str = Depends(get_current_user_id)):
    if not body.confirm:
        raise HTTPException(status_code=400, detail="Deletion requires confirm: true")
    client = get_service_client()

    # Crypto-shred first. Dropping the wrapped DEK makes every message and
    # memory permanently unreadable, so even if the auth delete below fails the
    # user's content is already gone in the only sense that matters (§4).
    client.table("user_keys").delete().eq("user_id", user_id).execute()

    # Then delete the account itself. App Store guideline 5.1.1(v) requires an
    # app that creates accounts to let the user delete the *account*, not just
    # its data — shredding the key alone would be a rejection.
    #
    # The schema does the rest: profiles, conversations and memories cascade,
    # while therapist_waitlist and safety_events are ON DELETE SET NULL, so
    # waitlist demand data survives the deletion by design.
    client.auth.admin.delete_user(user_id)

    return {"deleted": True}
