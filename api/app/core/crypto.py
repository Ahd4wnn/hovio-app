"""Envelope encryption. The only module allowed to touch raw key material.

HOVIO_MASTER_KEY wraps a per-user DEK (stored in user_keys.wrapped_dek).
Message and memory content is encrypted with the user's DEK. Account
deletion drops the user_keys row, which crypto-shreds everything under it
without needing to touch every message/memory row.
"""

import base64
import os

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

from ..config import get_settings

_NONCE_SIZE = 12


def _master_key_bytes() -> bytes:
    return base64.b64decode(get_settings().hovio_master_key)


def generate_dek() -> bytes:
    return AESGCM.generate_key(bit_length=256)


def wrap_dek(dek: bytes) -> bytes:
    aesgcm = AESGCM(_master_key_bytes())
    nonce = os.urandom(_NONCE_SIZE)
    return nonce + aesgcm.encrypt(nonce, dek, None)


def unwrap_dek(wrapped: bytes) -> bytes:
    aesgcm = AESGCM(_master_key_bytes())
    nonce, ciphertext = wrapped[:_NONCE_SIZE], wrapped[_NONCE_SIZE:]
    return aesgcm.decrypt(nonce, ciphertext, None)


def encrypt(plaintext: str, dek: bytes) -> bytes:
    aesgcm = AESGCM(dek)
    nonce = os.urandom(_NONCE_SIZE)
    return nonce + aesgcm.encrypt(nonce, plaintext.encode("utf-8"), None)


def decrypt(ciphertext: bytes, dek: bytes) -> str:
    aesgcm = AESGCM(dek)
    nonce, ct = ciphertext[:_NONCE_SIZE], ciphertext[_NONCE_SIZE:]
    return aesgcm.decrypt(nonce, ct, None).decode("utf-8")


def to_bytea_literal(data: bytes) -> str:
    """PostgREST/Postgres text-input form for a bytea column."""
    return "\\x" + data.hex()


def from_bytea_literal(value: str) -> bytes:
    return bytes.fromhex(value[2:] if value.startswith("\\x") else value)
