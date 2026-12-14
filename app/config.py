"""Configuration, read from the environment so the same image runs in dev and
production.

DATABASE_URL      sqlite:///./teachers_aid.db for local work,
                  postgresql+psycopg://user:pass@host/db in production
JWT_SECRET        signing key for access tokens (must be set in production)
JWT_TTL_HOURS     token lifetime, defaults to 30 days (a term)
MINISTRY_KEY      shared key the Ministry of Education app presents
SEED_DEMO         "1" to create the demo school on an empty database
"""

from __future__ import annotations

import os

# Local (non-Docker) runs: load backend/.env so GEMINI_API_KEY and friends are
# actually read. Docker / gunicorn already inject real environment variables,
# in which case load_dotenv finds no file and does nothing.
try:
    from dotenv import load_dotenv

    load_dotenv()
except Exception:  # pragma: no cover - python-dotenv is optional at import time
    pass


class Settings:
    def __init__(self) -> None:
        self.database_url = os.getenv("DATABASE_URL", "sqlite:///./teachers_aid.db")
        # Development default only: set JWT_SECRET in production. HS256 wants
        # at least 32 bytes, so the placeholder is deliberately long.
        self.jwt_secret = os.getenv("JWT_SECRET", "dev-only-secret-change-me-32-bytes-min")
        self.jwt_ttl_hours = int(os.getenv("JWT_TTL_HOURS", "720"))
        self.ministry_key = os.getenv("MINISTRY_KEY", "ministry-dev-key")
        self.vendor_key = os.getenv("VENDOR_KEY", "vendor-dev-key")
        self.seed_demo = os.getenv("SEED_DEMO", "1") == "1"


settings = Settings()
