"""Guardrails (§12): messages/hour rate limit, daily token cap, usage logging
for cost tracking. Deliberately does two small queries instead of a joined
one — keeps the PostgREST filter syntax unambiguous and easy to verify."""

from datetime import datetime, timedelta, timezone

from fastapi import HTTPException

from ..config import get_settings
from ..db import get_service_client

DAILY_CAP_MESSAGE = "I need to rest for today — let's pick this back up tomorrow."


def _user_conversation_ids(client, user_id: str) -> list[str]:
    result = client.table("conversations").select("id").eq("user_id", user_id).execute()
    return [row["id"] for row in (result.data or [])]


def check_rate_limit(user_id: str) -> None:
    settings = get_settings()
    client = get_service_client()
    conversation_ids = _user_conversation_ids(client, user_id)
    if not conversation_ids:
        return

    one_hour_ago = (datetime.now(timezone.utc) - timedelta(hours=1)).isoformat()
    result = (
        client.table("messages")
        .select("id", count="exact")
        .in_("conversation_id", conversation_ids)
        .eq("role", "user")
        .gte("created_at", one_hour_ago)
        .execute()
    )
    if (result.count or 0) >= settings.rate_limit_per_hour:
        raise HTTPException(
            status_code=429,
            detail="You're sending messages faster than I can keep up with — try again in a bit.",
        )


def daily_token_usage(user_id: str) -> int:
    client = get_service_client()
    start_of_day = datetime.now(timezone.utc).replace(
        hour=0, minute=0, second=0, microsecond=0
    ).isoformat()
    result = (
        client.table("token_usage")
        .select("total_tokens")
        .eq("user_id", user_id)
        .gte("created_at", start_of_day)
        .execute()
    )
    return sum(row["total_tokens"] for row in (result.data or []))


def is_over_daily_cap(user_id: str) -> bool:
    settings = get_settings()
    return daily_token_usage(user_id) >= settings.daily_token_cap


def log_token_usage(
    user_id: str, conversation_id: str, prompt_tokens: int, completion_tokens: int
) -> None:
    client = get_service_client()
    client.table("token_usage").insert(
        {
            "user_id": user_id,
            "conversation_id": conversation_id,
            "prompt_tokens": prompt_tokens,
            "completion_tokens": completion_tokens,
            "total_tokens": prompt_tokens + completion_tokens,
        }
    ).execute()
