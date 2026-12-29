"""Passwords, login tokens, recovery codes and attempt limits."""

import hashlib
import hmac
import secrets
from datetime import timedelta

import psycopg
from fastapi import HTTPException

# No 0/O or 1/I/L, so a code can be copied from paper.
_CODE_LETTERS = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"


def digest(value: str) -> bytes:
    return hashlib.sha256(value.encode()).digest()


def _scrypt(password: str, salt: bytes) -> bytes:
    return hashlib.scrypt(
        password.encode(), salt=salt, n=2**15, r=8, p=3, maxmem=2**26
    )


def hash_password(password: str) -> str:
    salt = secrets.token_bytes(16)
    return f"{salt.hex()}:{_scrypt(password, salt).hex()}"


# Checked when an email is unknown, so both cases take equally long.
_NOBODY = hash_password(secrets.token_hex())


def password_matches(password: str, stored: str | None) -> bool:
    salt, expected = (stored or _NOBODY).split(":")
    actual = _scrypt(password, bytes.fromhex(salt))
    return hmac.compare_digest(actual, bytes.fromhex(expected)) and stored is not None


def new_recovery_code() -> str:
    code = "".join(secrets.choice(_CODE_LETTERS) for _ in range(20))
    return "-".join(code[i : i + 5] for i in range(0, 20, 5))


def recovery_digest(code: str) -> bytes:
    return digest("".join(c for c in code.upper() if c.isalnum()))


def new_session(db: psycopg.Connection, user_id: int) -> str:
    """Only a hash of the token is stored, so a leaked table can't log in."""
    token = secrets.token_urlsafe(32)
    db.execute(
        "INSERT INTO sessions VALUES (%s, %s, now() + interval '180 days')",
        (digest(token), user_id),
    )
    return token


def limit(
    db: psycopg.Connection,
    key: str,
    most: int,
    minutes: int,
    message: str = "Too many attempts. Try again later.",
) -> None:
    """Counts one attempt and refuses once there are more than [most]."""
    row = db.execute(
        """
        INSERT INTO attempts AS a VALUES (%(key)s, 1, now() + %(wait)s)
        ON CONFLICT (key) DO UPDATE SET
            count = CASE WHEN a.resets_at < now() THEN 1 ELSE a.count + 1 END,
            resets_at = CASE WHEN a.resets_at < now()
                THEN now() + %(wait)s ELSE a.resets_at END
        RETURNING count
        """,
        {"key": digest(key), "wait": timedelta(minutes=minutes)},
    ).fetchone()
    if row["count"] > most:
        raise HTTPException(429, message)

