from pathlib import Path

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse
from fastapi.templating import Jinja2Templates

from .config import get_settings
from .routers import account as account_router
from .routers import admin as admin_router
from .routers import auth as auth_router
from .routers import chat as chat_router
from .routers import conversations as conversations_router
from .routers import help as help_router
from .routers import personas as personas_router
from .routers import waitlist as waitlist_router

app = FastAPI(title="Hovio API")

settings = get_settings()
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.allowed_origins_list,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth_router.router)
app.include_router(chat_router.router)
app.include_router(conversations_router.router)
app.include_router(waitlist_router.router)
app.include_router(help_router.router)
app.include_router(account_router.router)
app.include_router(personas_router.router)
app.include_router(admin_router.router)

templates = Jinja2Templates(directory=str(Path(__file__).parent / "templates"))


@app.get("/admin", response_class=HTMLResponse)
async def admin_dashboard(request: Request):
    """Public HTML shell — no data here. It prompts for the admin key and
    calls the protected /admin/api/* routes with it (§13 step 8)."""
    return templates.TemplateResponse(request, "admin.html")


@app.get("/health")
async def health():
    return {"status": "ok"}
