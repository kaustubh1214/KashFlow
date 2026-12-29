"""Postgres connection and tables."""

import os
import threading
from collections.abc import Iterator

import psycopg
from psycopg.rows import dict_row

SCHEMA = """
CREATE TABLE IF NOT EXISTS users (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    email TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    recovery_hash BYTEA NOT NULL,
    -- Goes up with every saved change. Phones ask for "everything after N".
    seq BIGINT NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS sessions (
    token_hash BYTEA PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES users ON DELETE CASCADE,
    expires_at TIMESTAMPTZ NOT NULL
);
CREATE INDEX IF NOT EXISTS sessions_user ON sessions (user_id);

-- There is deliberately no column for the original SMS or notification.
CREATE TABLE IF NOT EXISTS payments (
    user_id BIGINT NOT NULL REFERENCES users ON DELETE CASCADE,
    id TEXT NOT NULL,
    amount_paise BIGINT NOT NULL,
    is_debit BOOLEAN NOT NULL,
    at_ms BIGINT NOT NULL,
    payee TEXT,
    account TEXT,
    bank TEXT,
    channel TEXT NOT NULL,
    category TEXT NOT NULL,
    transfer BOOLEAN NOT NULL,
    deleted BOOLEAN NOT NULL,
    updated_ms BIGINT NOT NULL,
    seq BIGINT NOT NULL,
    PRIMARY KEY (user_id, id)
);
CREATE INDEX IF NOT EXISTS payments_seq ON payments (user_id, seq);

CREATE TABLE IF NOT EXISTS attempts (
    key BYTEA PRIMARY KEY,
    count INT NOT NULL,
    resets_at TIMESTAMPTZ NOT NULL
);
"""

_ready = False
_lock = threading.Lock()


def _create_tables(db: psycopg.Connection) -> None:
    global _ready
    with _lock:
        if _ready:
            return
        with db.transaction():
            # Two servers starting together must not create the same table.
            db.execute("SELECT pg_advisory_xact_lock(7205101)")
            db.execute(SCHEMA)
        _ready = True


def database() -> Iterator[psycopg.Connection]:
    """One connection per request. Neon's pooled address does the pooling."""
    with psycopg.connect(
        os.environ["DATABASE_URL"],
        autocommit=True,
        connect_timeout=10,
        # Pooled connections are shared, so prepared statements can't be used.
        prepare_threshold=None,
        row_factory=dict_row,
    ) as db:
        if not _ready:
            _create_tables(db)
        yield db
