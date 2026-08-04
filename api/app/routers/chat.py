"""Agent core (§7): conversation lifecycle + the SSE chat endpoint.

Orchestration: moderate -> assemble prompt -> completion with tools -> if
tool calls, execute and loop (max 3 iterations) -> stream final text. Tool
calls resolve via plain (non-streaming) completions so we can inspect
tool_calls before acting; only the final answer is genuinely streamed.
"""

import json
import logging
from datetime import datetime, timezone

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
from fastapi.responses import StreamingResponse
from pydantic import BaseModel

from ..core import crypto, rate_limit
from ..core.auth_deps import get_current_user_id
from ..core.keys import get_user_dek
from ..db import get_service_client
from ..services import llm, prompt, safety, summarizer
from ..services import tools as tools_module

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/chat", tags=["chat"])

MAX_TOOL_ITERATIONS = 3
HISTORY_LIMIT = 20
SUMMARIZE_AFTER_MESSAGES = 20


class CreateConversationRequest(BaseModel):
    persona_slug: str


class ConversationResponse(BaseModel):
    id: str
    persona_slug: str


class SwitchPersonaRequest(BaseModel):
    persona_slug: str


class SendMessageRequest(BaseModel):
    message: str


def _get_owned_conversation(client, conversation_id: str, user_id: str) -> dict:
    result = (
        client.table("conversations")
        .select("id,persona_slug,summarized,title")
        .eq("id", conversation_id)
        .eq("user_id", user_id)
        .execute()
    )
    if not result.data:
        raise HTTPException(status_code=404, detail="Conversation not found")
    return result.data[0]


def _load_persona(client, persona_slug: str) -> dict:
    result = client.table("personas").select("*").eq("slug", persona_slug).eq("active", True).execute()
    if not result.data:
        raise HTTPException(status_code=400, detail="Unknown persona")
    return result.data[0]


def _load_recent_messages(client, conversation_id: str, dek: bytes) -> list[dict]:
    result = (
        client.table("messages")
        .select("role,content_encrypted")
        .eq("conversation_id", conversation_id)
        .order("created_at", desc=True)
        .limit(HISTORY_LIMIT)
        .execute()
    )
    rows = list(reversed(result.data or []))
    messages = []
    for row in rows:
        ciphertext = crypto.from_bytea_literal(row["content_encrypted"])
        messages.append({"role": row["role"], "content": crypto.decrypt(ciphertext, dek)})
    return messages


def _store_message(client, conversation_id: str, role: str, text: str, dek: bytes) -> None:
    ciphertext = crypto.encrypt(text, dek)
    client.table("messages").insert(
        {
            "conversation_id": conversation_id,
            "role": role,
            "content_encrypted": crypto.to_bytea_literal(ciphertext),
        }
    ).execute()


def _sse(event_type: str, data: dict) -> str:
    return f"data: {json.dumps({'type': event_type, **data})}\n\n"


@router.post("/conversations", response_model=ConversationResponse)
async def create_conversation(
    body: CreateConversationRequest, user_id: str = Depends(get_current_user_id)
):
    client = get_service_client()
    _load_persona(client, body.persona_slug)
    result = client.table("conversations").insert(
        {"user_id": user_id, "persona_slug": body.persona_slug}
    ).execute()
    row = result.data[0]
    return ConversationResponse(id=row["id"], persona_slug=row["persona_slug"])


@router.patch("/conversations/{conversation_id}/persona", response_model=ConversationResponse)
async def switch_persona(
    conversation_id: str, body: SwitchPersonaRequest, user_id: str = Depends(get_current_user_id)
):
    client = get_service_client()
    convo = _get_owned_conversation(client, conversation_id, user_id)
    _load_persona(client, body.persona_slug)

    client.table("persona_switches").insert(
        {
            "user_id": user_id,
            "conversation_id": conversation_id,
            "from_persona": convo["persona_slug"],
            "to_persona": body.persona_slug,
        }
    ).execute()
    client.table("conversations").update({"persona_slug": body.persona_slug}).eq(
        "id", conversation_id
    ).execute()
    return ConversationResponse(id=conversation_id, persona_slug=body.persona_slug)


@router.post("/conversations/{conversation_id}/end")
async def end_conversation(
    conversation_id: str,
    background_tasks: BackgroundTasks,
    user_id: str = Depends(get_current_user_id),
):
    client = get_service_client()
    convo = _get_owned_conversation(client, conversation_id, user_id)
    client.table("conversations").update(
        {"ended_at": datetime.now(timezone.utc).isoformat()}
    ).eq("id", conversation_id).execute()
    if not convo["summarized"]:
        background_tasks.add_task(summarizer.summarize_conversation, conversation_id, user_id)
    return {"ended": True}


@router.post("/conversations/{conversation_id}/messages")
async def send_message(
    conversation_id: str,
    body: SendMessageRequest,
    background_tasks: BackgroundTasks,
    user_id: str = Depends(get_current_user_id),
):
    client = get_service_client()
    conversation = _get_owned_conversation(client, conversation_id, user_id)
    rate_limit.check_rate_limit(user_id)

    if rate_limit.is_over_daily_cap(user_id):
        async def cap_stream():
            yield _sse("message", {"delta": rate_limit.DAILY_CAP_MESSAGE})
            yield _sse(
                "done",
                {"crisis": False, "crisis_line": None, "offer_therapist": False, "grounding": None},
            )
            yield "data: [DONE]\n\n"

        return StreamingResponse(cap_stream(), media_type="text/event-stream")

    dek = await get_user_dek(user_id)
    persona = _load_persona(client, conversation["persona_slug"])

    profile = client.table("profiles").select("country_code").eq("id", user_id).execute()
    country_code = profile.data[0]["country_code"] if profile.data else None

    crisis_mode = await safety.moderate_message(user_id, conversation_id, body.message)
    _store_message(client, conversation_id, "user", body.message, dek)

    history = _load_recent_messages(client, conversation_id, dek)
    system_prompt = prompt.assemble_system_prompt(persona["voice_prompt"], crisis_mode)
    messages: list[dict] = [{"role": "system", "content": system_prompt}] + history

    tool_ctx = tools_module.ToolContext(user_id=user_id, conversation_id=conversation_id, dek=dek)
    offer_therapist = False
    grounding = None
    total_prompt_tokens = 0
    total_completion_tokens = 0

    for _ in range(MAX_TOOL_ITERATIONS):
        completion = await llm.chat_completion(messages, tools=tools_module.TOOL_SCHEMAS)
        if completion.usage:
            total_prompt_tokens += completion.usage.prompt_tokens
            total_completion_tokens += completion.usage.completion_tokens

        choice_message = completion.choices[0].message
        if not choice_message.tool_calls:
            break

        messages.append(
            {
                "role": "assistant",
                "content": choice_message.content or "",
                "tool_calls": [tc.model_dump() for tc in choice_message.tool_calls],
            }
        )
        for tool_call in choice_message.tool_calls:
            try:
                arguments = json.loads(tool_call.function.arguments or "{}")
            except json.JSONDecodeError:
                arguments = {}
            result = await tools_module.run_tool(tool_call.function.name, arguments, tool_ctx)
            if result.crisis:
                crisis_mode = True
            if result.offer_therapist:
                offer_therapist = True
            if result.grounding:
                grounding = result.grounding
            messages.append(
                {"role": "tool", "tool_call_id": tool_call.id, "content": result.content}
            )
    else:
        logger.warning("Tool loop hit max iterations for conversation %s", conversation_id)

    # Reassemble in case raise_concern flipped crisis_mode mid-loop, and drop
    # tools — the final call is plain-text streaming only.
    messages[0] = {
        "role": "system",
        "content": prompt.assemble_system_prompt(persona["voice_prompt"], crisis_mode),
    }

    crisis_card = safety.get_crisis_card(country_code) if crisis_mode else None
    usage_sink: dict = {}

    async def event_generator():
        full_text = ""
        try:
            async for delta in llm.stream_chat_completion(messages, usage_sink):
                full_text += delta
                yield _sse("message", {"delta": delta})
        except Exception:
            logger.exception("Streaming failed for conversation %s", conversation_id)
            if not full_text:
                full_text = "Something went wrong on my end — try sending that again."
                yield _sse("message", {"delta": full_text})

        _store_message(client, conversation_id, "assistant", full_text, dek)

        prompt_tokens = total_prompt_tokens + usage_sink.get("prompt_tokens", 0)
        completion_tokens = total_completion_tokens + usage_sink.get("completion_tokens", 0)
        rate_limit.log_token_usage(user_id, conversation_id, prompt_tokens, completion_tokens)

        # Name the conversation as soon as there's an exchange to name. Waiting
        # for the summarizer would leave every history row reading "New
        # conversation" until the conversation ended.
        if not conversation.get("title"):
            background_tasks.add_task(summarizer.generate_title, conversation_id, user_id)

        if not conversation["summarized"]:
            count_result = (
                client.table("messages")
                .select("id", count="exact")
                .eq("conversation_id", conversation_id)
                .execute()
            )
            if (count_result.count or 0) >= SUMMARIZE_AFTER_MESSAGES:
                background_tasks.add_task(summarizer.summarize_conversation, conversation_id, user_id)

        yield _sse(
            "done",
            {
                "crisis": crisis_mode,
                "crisis_line": crisis_card,
                "offer_therapist": offer_therapist,
                "grounding": grounding,
            },
        )
        yield "data: [DONE]\n\n"

    return StreamingResponse(
        event_generator(), media_type="text/event-stream", background=background_tasks
    )
