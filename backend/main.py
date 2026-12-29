"""KashFlow backend: login, a backup that syncs between phones, and AI answers.

The phone keeps the main copy and works without this. The text of a bank SMS or
notification is never accepted here.
"""

import hmac
import time
from typing import Annotated

import psycopg
from fastapi import Depends, FastAPI, HTTPException, Request
from fastapi.responses import JSONResponse
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from psycopg.types.json import Jsonb
from pydantic import BaseModel, ConfigDict, Field, StringConstraints

import ai
from db import database
from security import (
    digest,
    hash_password,
    limit,
    new_recovery_code,
    new_session,
    password_matches,
    recovery_digest,
)

PAGE = 500
MOST_PAYMENTS = 50_000
AI_A_DAY = 15

app = FastAPI(title="KashFlow")

Db = Annotated[psycopg.Connection, Depends(database)]


def _text(longest: int, pattern: str = r"^[^\x00]*$"):
    return Annotated[str, StringConstraints(max_length=longest, pattern=pattern)]


Email = Annotated[
    str,
    StringConstraints(
        strip_whitespace=True,
        to_lower=True,
        max_length=254,
        pattern=r"^[^@\s\x00]+@[^@\s\x00]+\.[^@\s\x00]+$",
    ),
]
Password = Annotated[str, StringConstraints(min_length=8, max_length=128)]
Millis = Annotated[int, Field(ge=0, le=4_102_444_800_000)]  # up to the year 2100


class Strict(BaseModel):
    # An unknown field, such as the message text, is refused, not ignored.
    model_config = ConfigDict(extra="forbid")


class Login(Strict):
    email: Email
    password: Password


class Reset(Strict):
    email: Email
    recovery_code: _text(40)
    new_password: Password


class Confirm(Strict):
    password: Password


class Payment(Strict):
    id: _text(100, r"^[\w-]+$")
    amount_paise: Annotated[int, Field(ge=0, le=2**53)]
    is_debit: bool
    at_ms: Millis
    payee: _text(200) | None = None
    account: _text(4, r"^\d*$") | None = None  # last digits only
    bank: _text(60) | None = None
    channel: _text(30) = "other"
    category: _text(60) = "Other"
    transfer: bool = False
    deleted: bool = False
    updated_ms: Millis


class Sync(Strict):
    since: Annotated[int, Field(ge=0, le=2**62)] = 0
    changes: Annotated[list[Payment], Field(max_length=PAGE)] = []


Rupees = Annotated[float, Field(ge=0, le=1e12)]
Name = _text(60)


class Paid(Strict):
    name: Name
    total: Rupees
    times: Annotated[int, Field(ge=1)]


class Largest(Strict):
    name: Name
    amount: Rupees
    day: Annotated[int, Field(ge=1, le=31)]
    category: Name


class Month(Strict):
    month: _text(20)
    in_progress: bool = False
    spent: Rupees
    spent_by_same_day: Rupees | None = None
    received: Rupees
    categories: Annotated[dict[Name, Rupees], Field(max_length=30)]
    paid_most_to: Annotated[list[Paid], Field(max_length=15)]
    largest_payments: Annotated[list[Largest], Field(max_length=8)]


class Figures(Strict):
    today: _text(20)
    monthly_budget: Rupees | None = None
    months: Annotated[list[Month], Field(max_length=6)]


class Turn(Strict):
    question: _text(300)
    answer: _text(2000)


class Question(Strict):
    question: Annotated[
        str, StringConstraints(strip_whitespace=True, min_length=1, max_length=300)
    ]
    figures: Figures
    earlier: Annotated[list[Turn], Field(max_length=3)] = []


class Names(Strict):
    names: Annotated[list[Name], Field(min_length=1, max_length=40)]


@app.exception_handler(ai.Unavailable)
def no_answer(_: Request, error: ai.Unavailable) -> JSONResponse:
    return JSONResponse({"detail": str(error)}, 503)


@app.exception_handler(psycopg.OperationalError)
def database_down(_: Request, __: psycopg.OperationalError) -> JSONResponse:
    return JSONResponse({"detail": "The database is busy. Try again."}, 503)


def current_user(
    db: Db,
    auth: Annotated[
        HTTPAuthorizationCredentials | None, Depends(HTTPBearer(auto_error=False))
    ],
) -> int:
    if auth:
        # Using the app keeps you logged in.
        session = db.execute(
            """
            UPDATE sessions SET expires_at = CASE
                WHEN expires_at < now() + interval '150 days'
                THEN now() + interval '180 days' ELSE expires_at END
            WHERE token_hash = %s AND expires_at > now()
            RETURNING user_id
            """,
            (digest(auth.credentials),),
        ).fetchone()
        if session:
            return session["user_id"]
    raise HTTPException(401, "Please log in again.")


User = Annotated[int, Depends(current_user)]


def _address(request: Request) -> str:
    return request.headers.get("x-real-ip") or request.client.host


def _limit_logins(db: psycopg.Connection, request: Request, email: str) -> None:
    limit(db, f"ip:{_address(request)}", 60, 15)
    limit(db, f"email:{email}", 10, 15)


@app.get("/")
def home() -> dict:
    return {"app": "KashFlow", "docs": "/docs"}


@app.get("/health")
def health(db: Db) -> dict:
    db.execute("SELECT 1")
    return {"ok": True}


@app.post("/auth/signup", status_code=201)
def signup(body: Login, request: Request, db: Db) -> dict:
    _limit_logins(db, request, body.email)
    code = new_recovery_code()
    try:
        with db.transaction():
            user = db.execute(
                """
                INSERT INTO users (email, password_hash, recovery_hash)
                VALUES (%s, %s, %s) RETURNING id
                """,
                (body.email, hash_password(body.password), recovery_digest(code)),
            ).fetchone()
            token = new_session(db, user["id"])
    except psycopg.errors.UniqueViolation:
        raise HTTPException(409, "This email already has an account.") from None
    return {"token": token, "recovery_code": code}


@app.post("/auth/login")
def login(body: Login, request: Request, db: Db) -> dict:
    _limit_logins(db, request, body.email)
    user = db.execute(
        "SELECT id, password_hash FROM users WHERE email = %s", (body.email,)
    ).fetchone()
    if not password_matches(body.password, user and user["password_hash"]):
        raise HTTPException(401, "Wrong email or password.")
    db.execute("DELETE FROM sessions WHERE expires_at < now()")
    db.execute("DELETE FROM attempts WHERE resets_at < now()")
    return {"token": new_session(db, user["id"])}


@app.post("/auth/reset")
def reset(body: Reset, request: Request, db: Db) -> dict:
    """Sets a new password with the recovery code, so no email is needed."""
    _limit_logins(db, request, body.email)
    code = new_recovery_code()
    with db.transaction():
        user = db.execute(
            "SELECT id, recovery_hash FROM users WHERE email = %s FOR UPDATE",
            (body.email,),
        ).fetchone()
        if not user or not hmac.compare_digest(
            bytes(user["recovery_hash"]), recovery_digest(body.recovery_code)
        ):
            raise HTTPException(401, "Wrong email or recovery code.")
        db.execute(
            "UPDATE users SET password_hash = %s, recovery_hash = %s WHERE id = %s",
            (hash_password(body.new_password), recovery_digest(code), user["id"]),
        )
        db.execute("DELETE FROM sessions WHERE user_id = %s", (user["id"],))
        token = new_session(db, user["id"])
    return {"token": token, "recovery_code": code}


@app.post("/auth/logout", status_code=204)
def logout(
    _: User,
    db: Db,
    auth: Annotated[HTTPAuthorizationCredentials, Depends(HTTPBearer())],
) -> None:
    db.execute(
        "DELETE FROM sessions WHERE token_hash = %s", (digest(auth.credentials),)
    )


@app.post("/account/delete", status_code=204)
def delete_account(body: Confirm, user_id: User, db: Db) -> None:
    """Erases the user and everything they backed up."""
    limit(db, f"delete:{user_id}", 10, 15)
    user = db.execute(
        "SELECT password_hash FROM users WHERE id = %s", (user_id,)
    ).fetchone()
    if not password_matches(body.password, user and user["password_hash"]):
        raise HTTPException(403, "Wrong password.")
    db.execute("DELETE FROM users WHERE id = %s", (user_id,))


def _limit_ai(db: psycopg.Connection, request: Request, user_id: int) -> None:
    """Everybody shares one small free allowance, so nobody may use it up."""
    message = "You have used today's AI answers. Try again tomorrow."
    limit(db, f"ai-ip:{_address(request)}", 3 * AI_A_DAY, 24 * 60, message)
    limit(db, f"ai:{user_id}", AI_A_DAY, 24 * 60, message)
    # An answer can take a minute. The database is not needed for it.
    db.close()


@app.post("/ai/ask")
def ask(body: Question, user_id: User, request: Request, db: Db) -> dict:
    """Answers a question about the figures the phone sends. Nothing is saved."""
    _limit_ai(db, request, user_id)
    figures = body.figures.model_dump(exclude_none=True)
    earlier = [turn.model_dump() for turn in body.earlier]
    return {"answer": ai.answer(body.question, figures, earlier)}


@app.post("/ai/categories")
def categories(body: Names, user_id: User, request: Request, db: Db) -> dict:
    """Suggests a category for shops the app does not know."""
    _limit_ai(db, request, user_id)
    return {"categories": ai.sort(body.names)}


@app.post("/sync")
def sync(body: Sync, user_id: User, db: Db) -> dict:
    """Saves this phone's changes and returns everything after [since].

    The newest edit of a payment wins. Sending the same changes twice is safe.
    """
    now = int(time.time() * 1000)
    changes: dict[str, dict] = {}
    for payment in body.changes:
        row = payment.model_dump()
        # A phone with a wrong clock must not win every later edit.
        row["updated_ms"] = min(row["updated_ms"], now)
        if payment.deleted:
            # Keep only the fact that it is gone.
            row.update(amount_paise=0, payee=None, account=None, bank=None)
            row.update(channel="other", category="Other", at_ms=0, transfer=False)
        old = changes.get(payment.id)
        if old is None or row["updated_ms"] > old["updated_ms"]:
            changes[payment.id] = row

    with db.transaction():
        # Locking the user keeps seq in order when two phones sync at once.
        user = db.execute(
            "SELECT seq FROM users WHERE id = %s FOR UPDATE", (user_id,)
        ).fetchone()
        if user is None:
            raise HTTPException(401, "Please log in again.")
        if changes:
            _save(db, user_id, user["seq"], list(changes.values()))
        rows = db.execute(
            """
            SELECT id, amount_paise, is_debit, at_ms, payee, account, bank,
                   channel, category, transfer, deleted, updated_ms, seq
            FROM payments WHERE user_id = %s AND seq > %s ORDER BY seq LIMIT %s
            """,
            (user_id, body.since, PAGE),
        ).fetchall()

    since = rows[-1]["seq"] if rows else body.since
    for row in rows:
        del row["seq"]
    return {"changes": rows, "since": since, "more": len(rows) == PAGE}


def _save(db: psycopg.Connection, user_id: int, seq: int, rows: list[dict]) -> None:
    db.execute(
        """
        INSERT INTO payments AS p
        SELECT %s, c.*, %s + row_number() OVER ()
        FROM jsonb_to_recordset(%s) AS c (
            id TEXT, amount_paise BIGINT, is_debit BOOLEAN, at_ms BIGINT,
            payee TEXT, account TEXT, bank TEXT, channel TEXT, category TEXT,
            transfer BOOLEAN, deleted BOOLEAN, updated_ms BIGINT
        )
        ON CONFLICT (user_id, id) DO UPDATE SET
            amount_paise = excluded.amount_paise, is_debit = excluded.is_debit,
            at_ms = excluded.at_ms, payee = excluded.payee,
            account = excluded.account, bank = excluded.bank,
            channel = excluded.channel, category = excluded.category,
            transfer = excluded.transfer, deleted = excluded.deleted,
            updated_ms = excluded.updated_ms, seq = excluded.seq
        WHERE excluded.updated_ms > p.updated_ms
        """,
        (user_id, seq, Jsonb(rows)),
    )
    db.execute("UPDATE users SET seq = seq + %s WHERE id = %s", (len(rows), user_id))
    # One person must not fill the free database for everybody.
    total = db.execute(
        "SELECT count(*) AS n FROM payments WHERE user_id = %s", (user_id,)
    ).fetchone()
    if total["n"] > MOST_PAYMENTS:
        raise HTTPException(413, "This backup is full.")
