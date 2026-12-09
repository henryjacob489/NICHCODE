"""Time helpers.

Everything is stored as naive UTC, which keeps SQLite and PostgreSQL behaving
the same way and avoids timezone drift between the phone and the server.
"""

from __future__ import annotations

from datetime import datetime, timezone


def utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)
