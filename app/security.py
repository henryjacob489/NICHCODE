"""Secret hashing and access tokens.

PINs are hashed with PBKDF2-HMAC-SHA256 (stdlib only, so the service has no
extra build step). Production should move to argon2 once the auth surface is
stable; the stored format carries its algorithm so both can coexist.
"""

from __future__ import annotations

import hashlib
import hmac
import os
from datetime import datetime, timedelta, timezone

import jwt

from .config import settings

# PINs are four digits, so their keyspace is tiny: a very high iteration count
# buys little (an attacker tries 10,000 values regardless) and costs real time
# on a school's phone or a small server. 20k keeps login snappy while still
# avoiding a plain hash. The stored format records the rounds, so old hashes
# keep verifying and the count can be raised later.
_PBKDF2_ROUNDS = 20_000


def hash_secret(secret: str, *, salt: bytes | None = None, rounds: int = _PBKDF2_ROUNDS) -> str:
    salt = salt or os.urandom(16)
    derived = hashlib.pbkdf2_hmac("sha256", secret.encode("utf-8"), salt, rounds)
    return f"pbkdf2_sha256${rounds}${salt.hex()}${derived.hex()}"


def verify_secret(secret: str, stored: str) -> bool:
    try:
        algorithm, rounds, salt_hex, hash_hex = stored.split("$")
    except ValueError:
        return False
    if algorithm != "pbkdf2_sha256":
        return False
    derived = hashlib.pbkdf2_hmac(
        "sha256", secret.encode("utf-8"), bytes.fromhex(salt_hex), int(rounds)
    )
    return hmac.compare_digest(derived.hex(), hash_hex)


def create_token(*, username: str, school_code: str, role: str) -> str:
    now = datetime.now(timezone.utc)
    payload = {
        "sub": username,
        "school": school_code,
        "role": role,
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(hours=settings.jwt_ttl_hours)).timestamp()),
    }
    return jwt.encode(payload, settings.jwt_secret, algorithm="HS256")


def decode_token(token: str) -> dict:
    """Raises jwt.PyJWTError when the token is invalid or expired."""
    return jwt.decode(token, settings.jwt_secret, algorithms=["HS256"])
