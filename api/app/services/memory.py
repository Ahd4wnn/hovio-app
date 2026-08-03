"""recall_memory / save_memory core logic (§7). Reused directly by tools.py
and by summarizer.py at the end of a conversation.
"""

from typing import Optional

from . import llm
from ..core import crypto
from ..db import get_service_client

# §7 specifies 0.75, but measured text-embedding-3-small cosine similarity
# between a stored fact and a genuinely relevant follow-up question lands
# well below that (~0.3 in testing) — at 0.75 recall_memory would almost
# never fire. Lowered based on that measurement; revisit with real usage data.
RECALL_THRESHOLD = 0.3
RECALL_COUNT = 5
DEDUP_THRESHOLD = 0.95


async def recall_memory(user_id: str, dek: bytes, query: str) -> list[str]:
    query_embedding = await llm.embed(query)
    client = get_service_client()
    result = client.rpc(
        "match_memories",
        {
            "p_user_id": user_id,
            "p_query_embedding": query_embedding,
            "p_match_threshold": RECALL_THRESHOLD,
            "p_match_count": RECALL_COUNT,
        },
    ).execute()

    memories = []
    for row in result.data or []:
        ciphertext = crypto.from_bytea_literal(row["content_encrypted"])
        memories.append(crypto.decrypt(ciphertext, dek))
    return memories


async def save_memory(
    user_id: str, dek: bytes, fact: str, source_conversation_id: Optional[str] = None
) -> bool:
    """Returns True if the memory was stored, False if skipped as a near-duplicate."""
    embedding = await llm.embed(fact)
    client = get_service_client()

    existing = client.rpc(
        "match_memories",
        {
            "p_user_id": user_id,
            "p_query_embedding": embedding,
            "p_match_threshold": DEDUP_THRESHOLD,
            "p_match_count": 1,
        },
    ).execute()
    if existing.data:
        return False

    ciphertext = crypto.encrypt(fact, dek)
    client.table("memories").insert(
        {
            "user_id": user_id,
            "content_encrypted": crypto.to_bytea_literal(ciphertext),
            "embedding": embedding,
            "source_conversation_id": source_conversation_id,
        }
    ).execute()
    return True
