"""Background task: after a conversation ends (or hits 20 messages), extract
durable facts from the transcript and store them as memories (§7).
"""

import json
import logging

from . import llm, memory
from ..core import crypto
from ..core.keys import get_user_dek
from ..db import get_service_client

logger = logging.getLogger(__name__)

_SUMMARY_INSTRUCTION = """Extract durable facts about the user from this conversation transcript —
things like their name, job, relationships, or an ongoing situation. Ignore
passing moods and one-off remarks. Respond with only a JSON array of short
plain-text facts, one per fact, and nothing else. If there are no durable
facts, respond with an empty array: []"""


def _parse_facts(raw: str) -> list[str]:
    text = raw.strip()
    if text.startswith("```"):
        text = text.strip("`")
        if text.lower().startswith("json"):
            text = text[4:]
        text = text.strip()
    try:
        facts = json.loads(text)
    except (json.JSONDecodeError, TypeError):
        return []
    if not isinstance(facts, list):
        return []
    return [f.strip() for f in facts if isinstance(f, str) and f.strip()]


async def summarize_conversation(conversation_id: str, user_id: str) -> None:
    client = get_service_client()
    convo = client.table("conversations").select("summarized").eq("id", conversation_id).execute()
    if not convo.data or convo.data[0]["summarized"]:
        return

    dek = await get_user_dek(user_id)

    messages_result = (
        client.table("messages")
        .select("role,content_encrypted")
        .eq("conversation_id", conversation_id)
        .order("created_at")
        .execute()
    )
    if not messages_result.data:
        return

    transcript_lines = []
    for row in messages_result.data:
        ciphertext = crypto.from_bytea_literal(row["content_encrypted"])
        text = crypto.decrypt(ciphertext, dek)
        transcript_lines.append(f"{row['role']}: {text}")
    transcript = "\n".join(transcript_lines)

    try:
        response = await llm.chat_completion(
            [
                {"role": "system", "content": _SUMMARY_INSTRUCTION},
                {"role": "user", "content": transcript},
            ]
        )
        facts = _parse_facts(response.choices[0].message.content or "[]")
    except Exception:
        logger.exception("Summarizer LLM call failed for conversation %s", conversation_id)
        facts = []

    for fact in facts:
        try:
            await memory.save_memory(user_id, dek, fact, conversation_id)
        except Exception:
            logger.exception("Failed to save summarized memory for conversation %s", conversation_id)

    client.table("conversations").update({"summarized": True}).eq("id", conversation_id).execute()


_TITLE_INSTRUCTION = """Write a short title for this conversation, from the user's point of view.

Rules:
- Four to six words, no more.
- Describe what the person is dealing with, not what the companion said.
- Sentence case. No quotes, no trailing full stop, no emoji.
- Plain and specific: "Putting off job applications", "The argument with your brother".
- Never clinical, never dramatic, never a diagnosis.

Respond with the title alone and nothing else."""


async def generate_title(conversation_id: str, user_id: str) -> None:
    """Name a conversation from its opening exchange.

    Runs once, in the background, as soon as there is something to name — the
    history list is useless while every row reads "New conversation", and
    waiting for the conversation to end would leave it that way for hours.
    """
    client = get_service_client()
    convo = client.table("conversations").select("title").eq("id", conversation_id).execute()
    if not convo.data or convo.data[0].get("title"):
        return

    dek = await get_user_dek(user_id)
    messages_result = (
        client.table("messages")
        .select("role,content_encrypted")
        .eq("conversation_id", conversation_id)
        .order("created_at")
        .limit(4)
        .execute()
    )
    if not messages_result.data:
        return

    lines = []
    for row in messages_result.data:
        text = crypto.decrypt(crypto.from_bytea_literal(row["content_encrypted"]), dek)
        lines.append(f"{row['role']}: {text}")

    try:
        response = await llm.chat_completion(
            [
                {"role": "system", "content": _TITLE_INSTRUCTION},
                {"role": "user", "content": "\n".join(lines)},
            ]
        )
        title = (response.choices[0].message.content or "").strip().strip('"').strip()
    except Exception:
        logger.exception("Title generation failed for conversation %s", conversation_id)
        return

    if not title:
        return
    # Belt and braces: the model is told four to six words, but a runaway
    # response must never blow out the history row.
    title = title.splitlines()[0][:80]
    # The model is asked for sentence case and often returns all lowercase, so
    # enforce the leading capital rather than relying on it. Only the first
    # character — .capitalize() would lowercase names like "Kai".
    title = title[0].upper() + title[1:]
    client.table("conversations").update({"title": title}).eq("id", conversation_id).execute()
