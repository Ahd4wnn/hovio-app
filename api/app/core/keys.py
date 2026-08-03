"""Fetches a user's wrapped DEK and unwraps it. Bridges db.py and crypto.py
so crypto.py stays free of DB calls and db.py stays free of key material.
"""

from fastapi import HTTPException

from ..db import get_service_client
from . import crypto


async def get_user_dek(user_id: str) -> bytes:
    client = get_service_client()
    result = client.table("user_keys").select("wrapped_dek").eq("user_id", user_id).execute()
    if not result.data:
        raise HTTPException(status_code=409, detail="Account not provisioned yet")
    wrapped = crypto.from_bytea_literal(result.data[0]["wrapped_dek"])
    return crypto.unwrap_dek(wrapped)
