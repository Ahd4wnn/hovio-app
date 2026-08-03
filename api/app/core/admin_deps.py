"""Service-role auth for the admin dashboard (§13 step 8). Refuses everything
until ADMIN_API_KEY is set — no default-open posture."""

from fastapi import Header, HTTPException

from ..config import get_settings


async def require_admin(x_admin_key: str = Header(...)) -> None:
    settings = get_settings()
    if not settings.admin_api_key:
        raise HTTPException(status_code=403, detail="Admin API not configured")
    if x_admin_key != settings.admin_api_key:
        raise HTTPException(status_code=403, detail="Invalid admin key")
