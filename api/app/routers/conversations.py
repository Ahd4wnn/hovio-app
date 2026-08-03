"""History screen (§9): list past conversations and reopen one to read its
decrypted messages."""

from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel

from ..core import crypto
from ..core.auth_deps import get_current_user_id
from ..core.keys import get_user_dek
from ..db import get_service_client

router = APIRouter(prefix="/conversations", tags=["conversations"])


class ConversationSummary(BaseModel):
    id: str
    persona_slug: str
    title: Optional[str] = None
    started_at: str
    ended_at: Optional[str] = None


class MessageOut(BaseModel):
    id: str
    role: str
    content: str
    created_at: str


@router.get("", response_model=list[ConversationSummary])
async def list_conversations(user_id: str = Depends(get_current_user_id)):
    client = get_service_client()
    result = (
        client.table("conversations")
        .select("id,persona_slug,title,started_at,ended_at")
        .eq("user_id", user_id)
        .order("started_at", desc=True)
        .execute()
    )
    return [ConversationSummary(**row) for row in (result.data or [])]


@router.get("/{conversation_id}/messages", response_model=list[MessageOut])
async def get_conversation_messages(
    conversation_id: str, user_id: str = Depends(get_current_user_id)
):
    client = get_service_client()
    owned = (
        client.table("conversations")
        .select("id")
        .eq("id", conversation_id)
        .eq("user_id", user_id)
        .execute()
    )
    if not owned.data:
        raise HTTPException(status_code=404, detail="Conversation not found")

    dek = await get_user_dek(user_id)
    result = (
        client.table("messages")
        .select("id,role,content_encrypted,created_at")
        .eq("conversation_id", conversation_id)
        .order("created_at")
        .execute()
    )

    messages = []
    for row in result.data or []:
        ciphertext = crypto.from_bytea_literal(row["content_encrypted"])
        messages.append(
            MessageOut(
                id=row["id"],
                role=row["role"],
                content=crypto.decrypt(ciphertext, dek),
                created_at=row["created_at"],
            )
        )
    return messages
