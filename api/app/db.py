from functools import lru_cache

from supabase import Client, create_client

from .config import get_settings


@lru_cache
def get_service_client() -> Client:
    """Server-side client using the service-role key. Bypasses RLS —
    every call site is responsible for scoping queries to the right user."""
    settings = get_settings()
    return create_client(settings.supabase_url, settings.supabase_service_key)
