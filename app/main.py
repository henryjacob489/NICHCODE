"""Application factory."""

from __future__ import annotations

from pathlib import Path

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, RedirectResponse
from fastapi.staticfiles import StaticFiles

from .config import settings
from .db import Base, make_engine, make_session_factory
from .routers import ai, auth, ministry, portal, schools, sync, vendor
from .seed import seed_demo

STATIC_DIR = Path(__file__).resolve().parent.parent / "static"


def create_app(database_url: str | None = None, *, seed: bool | None = None) -> FastAPI:
    url = database_url or settings.database_url
    engine = make_engine(url)
    Base.metadata.create_all(engine)
    session_factory = make_session_factory(engine)

    app = FastAPI(
        title="Teacher's Aid API",
        version="0.1.0",
        description="School records, result compilation and TRCN compliance for Teacher's Aid.",
    )
    app.state.session_factory = session_factory
    app.state.engine = engine

    app.add_middleware(
        CORSMiddleware,
        allow_origins=["*"],
        allow_methods=["*"],
        allow_headers=["*"],
    )

    # THIS LINE ALLOWS THE SERVER TO SHOW YOUR IMAGES
    app.mount("/static", StaticFiles(directory=STATIC_DIR), name="static")

    app.include_router(auth.router)
    app.include_router(sync.router)
    app.include_router(ministry.router)
    app.include_router(vendor.router)
    app.include_router(schools.router)
    app.include_router(portal.router)
    app.include_router(ai.router, prefix="/api")

    # Serve the PWA consoles
    console_dir = STATIC_DIR / "vendor"
    if console_dir.is_dir():
        app.mount("/console", StaticFiles(directory=console_dir, html=True), name="vendor-console")

    ministry_dir = STATIC_DIR / "ministry"
    if ministry_dir.is_dir():
        app.mount(
            "/ministry",
            StaticFiles(directory=ministry_dir, html=True),
            name="ministry-console",
        )

    # Serve the new landing page
    @app.get("/", include_in_schema=False)
    def root():
        return FileResponse(STATIC_DIR / "landing.html")

    @app.get("/health", tags=["ops"])
    def health() -> dict:
        return {"status": "ok", "version": app.version}

    should_seed = settings.seed_demo if seed is None else seed
    if should_seed:
        seed_demo(session_factory)

    return app
app = create_app()