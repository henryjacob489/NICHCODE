"""Application factory.

Run with:
    uvicorn app.main:create_app --factory --reload

The factory keeps the database URL injectable, so tests run against an
in-memory SQLite database and production runs against PostgreSQL.
"""

from __future__ import annotations

from pathlib import Path

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse, RedirectResponse
from fastapi.staticfiles import StaticFiles

from .config import settings
from .db import Base, make_engine, make_session_factory
from .routers import auth, ministry, portal, schools, sync, vendor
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

    app.include_router(auth.router)
    app.include_router(sync.router)
    app.include_router(ministry.router)
    app.include_router(vendor.router)
    app.include_router(schools.router)
    app.include_router(portal.router)

    # The vendor console is a separate PWA, served by this API so it needs no
    # second deployment. Its pages live in backend/static/vendor.
    console_dir = STATIC_DIR / "vendor"
    if console_dir.is_dir():
        app.mount("/console", StaticFiles(directory=console_dir, html=True), name="vendor-console")

    # The Ministry console is another separate PWA. The API routes above are
    # matched first, so /ministry/trcn stays JSON while /ministry/ serves pages.
    ministry_dir = STATIC_DIR / "ministry"
    if ministry_dir.is_dir():
        app.mount(
            "/ministry",
            StaticFiles(directory=ministry_dir, html=True),
            name="ministry-console",
        )

    @app.get("/", include_in_schema=False)
    def root():
        if not (console_dir.is_dir() or ministry_dir.is_dir()):
            return RedirectResponse(url="/docs")
        vendor = '<li><a href="/console/"><strong>Vendor console</strong><br>Register schools and licences</a></li>' if console_dir.is_dir() else ''
        ministry = '<li><a href="/ministry/"><strong>Ministry console</strong><br>TRCN compliance register</a></li>' if ministry_dir.is_dir() else ''
        return HTMLResponse(
            f"""<!doctype html>
<html><head><meta charset="utf-8"><title>Teacher's Aid</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
body{{font-family:system-ui,sans-serif;background:#f5f7fc;color:#17233d;margin:0;padding:40px}}
h1{{font-size:22px}} ul{{list-style:none;padding:0;display:grid;gap:14px;max-width:520px}}
a{{display:block;padding:18px;background:#fff;border:1px solid #e8ecf4;border-radius:14px;color:#4257d6;text-decoration:none}}
a:hover{{border-color:#4257d6}} small{{color:#74809a}}
</style></head>
<body><h1>Teacher's Aid</h1><small>Choose a console</small>
<ul>{vendor}{ministry}<li><a href="/docs"><strong>API documentation</strong><br>For developers</a></li></ul>
</body></html>"""
        )

    @app.get("/health", tags=["ops"])
    def health() -> dict:
        return {"status": "ok", "version": app.version}

    should_seed = settings.seed_demo if seed is None else seed
    if should_seed:
        seed_demo(session_factory)

    return app
