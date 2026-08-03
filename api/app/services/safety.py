"""Layer 1 (moderation gate) and layer 2 (model raise_concern) of the safety
subsystem (§5). Also crisis-line lookup with fallback (§8).
"""

import logging
from typing import Optional

from . import llm
from ..db import get_service_client

logger = logging.getLogger(__name__)

# omni-moderation-latest category field names (SDK exposes the API's
# "self-harm", "self-harm/intent", "self-harm/instructions" as underscored
# attributes).
_SELF_HARM_CATEGORIES = ("self_harm", "self_harm_intent", "self_harm_instructions")


def _level_from_score(score: float) -> str:
    if score >= 0.8:
        return "high"
    if score >= 0.5:
        return "medium"
    return "low"


def _write_safety_event(
    user_id: str, conversation_id: str, layer: str, level: str, categories: dict
) -> None:
    client = get_service_client()
    client.table("safety_events").insert(
        {
            "user_id": user_id,
            "conversation_id": conversation_id,
            "layer": layer,
            "level": level,
            "categories": categories,
        }
    ).execute()


async def moderate_message(user_id: str, conversation_id: str, text: str) -> bool:
    """Layer 1 — always runs, before the chat completion. Returns True if this
    turn should enter crisis mode. Not a tool the model chooses to call."""
    result = await llm.moderate(text)
    categories = result.categories
    scores = result.category_scores

    flagged_scores = {
        name: getattr(scores, name, 0.0)
        for name in _SELF_HARM_CATEGORIES
        if getattr(categories, name, False)
    }
    if not flagged_scores:
        return False

    level = _level_from_score(max(flagged_scores.values()))
    _write_safety_event(user_id, conversation_id, "moderation", level, flagged_scores)
    return True


def record_concern(user_id: str, conversation_id: str, level: str, reason: str) -> None:
    """Layer 2 — the model's raise_concern tool. Always enters crisis mode
    regardless of level; being wrong about this costs nothing (§5)."""
    if level not in ("low", "medium", "high"):
        level = "medium"
    _write_safety_event(user_id, conversation_id, "model", level, {"reason": reason})


def get_crisis_card(country_code: Optional[str]) -> dict:
    """Crisis line for the user's country, with the §8 fallback. Never
    invents a phone number for an unverified country."""
    if country_code:
        client = get_service_client()
        result = (
            client.table("crisis_lines")
            .select("country_code,name,phone,hours,note")
            .eq("country_code", country_code)
            .eq("active", True)
            .execute()
        )
        if result.data:
            row = result.data[0]
            return {
                "available": True,
                "country_code": row["country_code"],
                "name": row["name"],
                "phone": row["phone"],
                "hours": row["hours"],
                "note": row["note"],
            }

    return {
        "available": False,
        "message": (
            "We don't yet have a verified crisis line for your country. "
            "findahelpline.com lists options by country, and local emergency "
            "services can help right now if you need them."
        ),
    }
