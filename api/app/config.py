from functools import lru_cache
from typing import Optional

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    supabase_url: str
    supabase_anon_key: str
    supabase_service_key: str
    supabase_jwt_secret: str
    openai_api_key: str
    hovio_master_key: str
    allowed_origins: str = "http://localhost:8000"

    # Guardrails (§12). Not in .env.example on purpose — sane defaults that
    # Adon can override per-environment without touching code.
    rate_limit_per_hour: int = 60
    daily_token_cap: int = 50_000

    # Admin dashboard (§13 step 8). Unset by default; admin routes refuse
    # all requests until this is configured, rather than defaulting open.
    admin_api_key: Optional[str] = None

    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8")

    @property
    def allowed_origins_list(self) -> list[str]:
        return [origin.strip() for origin in self.allowed_origins.split(",") if origin.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
