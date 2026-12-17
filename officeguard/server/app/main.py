"""OfficeGuard API - multi-tenant (SaaS) laptop monitoring & control."""
import logging

from datetime import datetime, timezone

from fastapi import FastAPI, HTTPException, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles
from sqlalchemy import text

from . import __version__
from .core.config import settings
from .core.db import Base, SessionLocal, engine
from .core.security import SecurityHeaders
from .routers import agent, analytics, auth, devices, org, policies

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
log = logging.getLogger("officeguard")


def create_app() -> FastAPI:
    settings.secret()  # fail fast if production secret is missing
    if not settings.production:
        Base.metadata.create_all(engine)  # production uses Alembic migrations
    settings.data_dir.mkdir(parents=True, exist_ok=True)

    app = FastAPI(title="OfficeGuard API", version=__version__,
                  docs_url=None if settings.production else "/docs", redoc_url=None,
                  openapi_url=None if settings.production else "/openapi.json")
    app.add_middleware(SecurityHeaders)
    if settings.cors_origins:
        app.add_middleware(CORSMiddleware, allow_origins=list(settings.cors_origins),
                           allow_methods=["*"], allow_headers=["*"])

    @app.exception_handler(RequestValidationError)
    async def readable_validation(_: Request, exc: RequestValidationError):
        msgs = []
        for e in exc.errors():
            field = ".".join(str(x) for x in e["loc"] if x not in ("body", "query", "path"))
            msgs.append(f"{field}: {e['msg'].removeprefix('Value error, ')}" if field else e["msg"])
        return JSONResponse({"detail": "; ".join(msgs)}, status_code=422)

    @app.get("/api/health", tags=["health"])
    def health():
        try:
            with SessionLocal() as db:
                db.execute(text("SELECT 1"))
            return {"status": "ok", "version": __version__}
        except Exception:
            log.exception("health check failed")
            return JSONResponse({"status": "error", "version": __version__}, status_code=503)

    # Laptop installer, put on the server by the operator (deploy/install_ubuntu.sh copies it).
    # Public on purpose: it is useless without the company's enrollment token.
    installer = settings.data_dir / "downloads" / "OfficeGuard-Setup.exe"

    @app.get("/api/installer", tags=["health"])
    def installer_info():
        if not installer.is_file():
            return {"available": False}
        st = installer.stat()
        return {"available": True, "url": "/download/OfficeGuard-Setup.exe", "size": st.st_size,
                "updated": datetime.fromtimestamp(st.st_mtime, timezone.utc).isoformat()}

    @app.get("/download/OfficeGuard-Setup.exe", include_in_schema=False)
    def download_installer():
        if not installer.is_file():
            raise HTTPException(404, "The installer has not been put on this server yet")
        return FileResponse(installer, filename="OfficeGuard-Setup.exe",
                            media_type="application/vnd.microsoft.portable-executable")

    for r in (auth.router, agent.router, devices.router, policies.router, org.router, analytics.router):
        app.include_router(r)

    if settings.run_background_jobs:
        from .services.maintenance import start_background
        start_background()

    if settings.dashboard_dir.exists():
        app.mount("/", StaticFiles(directory=settings.dashboard_dir, html=True), name="dashboard")
    log.info("OfficeGuard %s started (env=%s)", __version__, settings.env)
    return app


app = create_app()
