"""Admin dashboard API (§13 step 8): waitlist demand by country/region,
persona switch counts, safety-event review queue, crisis-line editor. All
routes require X-Admin-Key. Aggregation is done in Python rather than SQL
GROUP BY — simplest thing that works at this stage's data volume.
"""

from collections import Counter
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel

from ..core.admin_deps import require_admin
from ..db import get_service_client

router = APIRouter(prefix="/admin/api", tags=["admin"], dependencies=[Depends(require_admin)])


class WaitlistStats(BaseModel):
    by_country: dict[str, int]
    by_region: dict[str, int]
    total: int


class PersonaSwitchStats(BaseModel):
    by_target_persona: dict[str, int]
    total: int


class SafetyEventOut(BaseModel):
    id: str
    user_id: Optional[str] = None
    conversation_id: Optional[str] = None
    layer: str
    level: str
    categories: Optional[dict] = None
    reviewed: bool
    created_at: str


class ReviewUpdate(BaseModel):
    reviewed: bool = True


class CrisisLineOut(BaseModel):
    country_code: str
    name: str
    phone: str
    hours: Optional[str] = None
    note: Optional[str] = None
    active: bool


class CrisisLineUpsert(BaseModel):
    country_code: str
    name: str
    phone: str
    hours: Optional[str] = None
    note: Optional[str] = None
    active: bool = True


@router.get("/stats/waitlist", response_model=WaitlistStats)
async def waitlist_stats():
    client = get_service_client()
    result = client.table("therapist_waitlist").select("country_code,region").execute()
    rows = result.data or []
    by_country = Counter(row["country_code"] or "unknown" for row in rows)
    by_region = Counter(row["region"] or "unknown" for row in rows)
    return WaitlistStats(by_country=dict(by_country), by_region=dict(by_region), total=len(rows))


@router.get("/stats/persona-switches", response_model=PersonaSwitchStats)
async def persona_switch_stats():
    client = get_service_client()
    result = client.table("persona_switches").select("to_persona").execute()
    rows = result.data or []
    by_target = Counter(row["to_persona"] for row in rows)
    return PersonaSwitchStats(by_target_persona=dict(by_target), total=len(rows))


@router.get("/safety-events", response_model=list[SafetyEventOut])
async def list_safety_events(reviewed: Optional[bool] = None, limit: int = 100):
    client = get_service_client()
    query = client.table("safety_events").select("*").order("created_at", desc=True).limit(limit)
    if reviewed is not None:
        query = query.eq("reviewed", reviewed)
    result = query.execute()
    return [SafetyEventOut(**row) for row in (result.data or [])]


@router.patch("/safety-events/{event_id}", response_model=SafetyEventOut)
async def review_safety_event(event_id: str, body: ReviewUpdate):
    client = get_service_client()
    result = (
        client.table("safety_events")
        .update({"reviewed": body.reviewed})
        .eq("id", event_id)
        .execute()
    )
    if not result.data:
        raise HTTPException(status_code=404, detail="Safety event not found")
    return SafetyEventOut(**result.data[0])


@router.get("/crisis-lines", response_model=list[CrisisLineOut])
async def list_crisis_lines():
    client = get_service_client()
    result = client.table("crisis_lines").select("*").order("country_code").execute()
    return [CrisisLineOut(**row) for row in (result.data or [])]


@router.put("/crisis-lines", response_model=CrisisLineOut)
async def upsert_crisis_line(body: CrisisLineUpsert):
    """Adon fills these in per market after verifying each number directly (§8)."""
    client = get_service_client()
    result = client.table("crisis_lines").upsert(body.model_dump()).execute()
    return CrisisLineOut(**result.data[0])
