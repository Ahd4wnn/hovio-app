"""Single place all OpenAI traffic goes through (§3). Swap the model here,
nowhere else. Every call is wrapped with retry (3 attempts, exponential
backoff) and a 30s timeout.
"""

import asyncio
import logging
from functools import lru_cache
from typing import Any, AsyncIterator, Optional

from openai import (
    APIConnectionError,
    APITimeoutError,
    AsyncOpenAI,
    RateLimitError,
)

from ..config import get_settings

logger = logging.getLogger(__name__)

CHAT_MODEL = "gpt-4.1-nano-2025-04-14"
EMBED_MODEL = "text-embedding-3-small"
MODERATION_MODEL = "omni-moderation-latest"

CHAT_PARAMS: dict[str, Any] = {
    "temperature": 0.8,
    "max_tokens": 400,
    "presence_penalty": 0.3,
}

_TIMEOUT_SECONDS = 30.0
_MAX_ATTEMPTS = 3
_RETRYABLE = (APITimeoutError, APIConnectionError, RateLimitError)


@lru_cache
def _client() -> AsyncOpenAI:
    settings = get_settings()
    return AsyncOpenAI(api_key=settings.openai_api_key, timeout=_TIMEOUT_SECONDS)


async def _with_retry(fn, *args, **kwargs):
    delay = 1.0
    last_exc: Optional[Exception] = None
    for attempt in range(_MAX_ATTEMPTS):
        try:
            return await fn(*args, **kwargs)
        except _RETRYABLE as exc:
            last_exc = exc
            logger.warning("OpenAI call failed (attempt %d/%d): %s", attempt + 1, _MAX_ATTEMPTS, exc)
            if attempt == _MAX_ATTEMPTS - 1:
                break
            await asyncio.sleep(delay)
            delay *= 2
    assert last_exc is not None
    raise last_exc


async def chat_completion(messages: list[dict], tools: Optional[list[dict]] = None):
    """One non-streaming completion. Used for the tool-resolution loop, where
    we need the full tool_calls payload before we can act on it."""
    client = _client()
    kwargs: dict[str, Any] = dict(model=CHAT_MODEL, messages=messages, **CHAT_PARAMS)
    if tools:
        kwargs["tools"] = tools
        kwargs["tool_choice"] = "auto"
    return await _with_retry(client.chat.completions.create, **kwargs)


async def stream_chat_completion(
    messages: list[dict], usage_sink: Optional[dict] = None
) -> AsyncIterator[str]:
    """Final turn only, once tool calls are resolved (§7). Yields text deltas.

    If usage_sink is given, its prompt_tokens/completion_tokens keys are
    populated from the stream's final usage chunk (for token-usage logging)."""
    client = _client()
    stream = await _with_retry(
        client.chat.completions.create,
        model=CHAT_MODEL,
        messages=messages,
        stream=True,
        stream_options={"include_usage": True},
        **CHAT_PARAMS,
    )
    async for chunk in stream:
        if usage_sink is not None and chunk.usage is not None:
            usage_sink["prompt_tokens"] = chunk.usage.prompt_tokens
            usage_sink["completion_tokens"] = chunk.usage.completion_tokens
        if not chunk.choices:
            continue
        delta = chunk.choices[0].delta.content
        if delta:
            yield delta


async def moderate(text: str):
    """Returns the OpenAI moderation result for a single input (§5 layer 1)."""
    client = _client()
    resp = await _with_retry(client.moderations.create, model=MODERATION_MODEL, input=text)
    return resp.results[0]


async def embed(text: str) -> list[float]:
    client = _client()
    resp = await _with_retry(client.embeddings.create, model=EMBED_MODEL, input=text)
    return resp.data[0].embedding
