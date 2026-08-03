"""Companion picker (§9 screen 3, chat header switcher). voice_prompt is
intentionally excluded from the response — it's a model instruction, not
user-facing copy."""

from fastapi import APIRouter, Depends
from pydantic import BaseModel

from ..core.auth_deps import get_current_user_id
from ..db import get_service_client

router = APIRouter(prefix="/personas", tags=["personas"])


class PersonaOut(BaseModel):
    slug: str
    name: str
    tagline: str
    sample_line: str
    display_order: int | None = None


@router.get("", response_model=list[PersonaOut])
async def list_personas(user_id: str = Depends(get_current_user_id)):
    client = get_service_client()
    result = (
        client.table("personas")
        .select("slug,name,tagline,sample_line,display_order")
        .eq("active", True)
        .order("display_order")
        .execute()
    )
    return [PersonaOut(**row) for row in (result.data or [])]
