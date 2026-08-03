"""Help screen (§9): static, no auth, always reachable. "Someone in crisis at
2am must never hit a signup wall to reach a crisis line" — hard requirement.
"""

from typing import Optional

from fastapi import APIRouter
from pydantic import BaseModel

from ..services import safety

router = APIRouter(prefix="/help", tags=["help"])

ABOUT_TEXT = (
    "Hovio is an AI companion you can talk to any time. It is not therapy, "
    "counselling, or medical care, and it can't diagnose or treat anything. "
    "If you're looking for a licensed professional, tell your companion and "
    "it can point you toward the therapist waitlist."
)


class HelpInfo(BaseModel):
    about: str


class CrisisLineOut(BaseModel):
    available: bool
    country_code: Optional[str] = None
    name: Optional[str] = None
    phone: Optional[str] = None
    hours: Optional[str] = None
    note: Optional[str] = None
    message: Optional[str] = None


@router.get("", response_model=HelpInfo)
async def help_info():
    return HelpInfo(about=ABOUT_TEXT)


@router.get("/crisis-line", response_model=CrisisLineOut)
async def crisis_line(country_code: Optional[str] = None):
    return CrisisLineOut(**safety.get_crisis_card(country_code))
