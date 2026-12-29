"""Runs against a real, empty Postgres. Never point this at the live database.

    TEST_DATABASE_URL=postgresql://... python -m pytest
"""

import os
import time
from concurrent.futures import ThreadPoolExecutor
from uuid import uuid4

import psycopg
import pytest

os.environ["DATABASE_URL"] = os.environ["TEST_DATABASE_URL"]

from fastapi.testclient import TestClient  # noqa: E402

import main  # noqa: E402

PASSWORD = "correct horse"
NOW = int(time.time() * 1000)


@pytest.fixture
def api():
    # Its own address, so one test's attempts don't count against another's.
    return TestClient(main.app, headers={"x-real-ip": uuid4().hex})


def sql(query, *values):
    with psycopg.connect(os.environ["DATABASE_URL"], autocommit=True) as db:
        return db.execute(query, values).fetchall()


def signup(api, email=None):
    email = email or f"{uuid4().hex}@example.com"
    reply = api.post("/auth/signup", json={"email": email, "password": PASSWORD})
    assert reply.status_code == 201, reply.text
    return email, reply.json()


def bearer(token):
    return {"Authorization": f"Bearer {token}"}


def payment(id="p1", **changes):
    return {
        "id": id,
        "amount_paise": 24000,
        "is_debit": True,
        "at_ms": NOW - 5000,
        "payee": "swiggy",
        "account": "1234",
        "bank": "Kotak",
        "channel": "upi",
        "category": "Food",
        "transfer": False,
        "deleted": False,
        "updated_ms": NOW - 5000,
    } | changes


def sync(api, token, *changes, since=0):
    reply = api.post(
        "/sync",
        json={"since": since, "changes": list(changes)},
        headers=bearer(token),
    )
    assert reply.status_code == 200, reply.text
    return reply.json()


def test_health(api):
    assert api.get("/").status_code == 200
    assert api.get("/health").json() == {"ok": True}


def test_login(api):
    email, _ = signup(api)
    good = api.post("/auth/login", json={"email": email.upper(), "password": PASSWORD})
    assert good.status_code == 200
    assert sync(api, good.json()["token"])["changes"] == []
    bad = api.post("/auth/login", json={"email": email, "password": "wrong password"})
    nobody = api.post(
        "/auth/login", json={"email": "nobody@example.com", "password": PASSWORD}
    )
    assert bad.status_code == nobody.status_code == 401
    assert bad.json() == nobody.json()


def test_same_email_twice(api):
    email, _ = signup(api)
    again = api.post("/auth/signup", json={"email": email, "password": PASSWORD})
    assert again.status_code == 409


def test_secrets_are_stored_hashed(api):
    email, account = signup(api)
    everything = str(sql("SELECT u.*, s.* FROM users u JOIN sessions s ON s.user_id = u.id WHERE email = %s", email))
    for secret in (PASSWORD, account["token"], account["recovery_code"]):
        assert secret not in everything


@pytest.mark.parametrize("headers", [{}, bearer("made-up"), {"Authorization": "x"}])
def test_sync_needs_login(api, headers):
    assert api.post("/sync", json={}, headers=headers).status_code == 401


def test_restore_on_a_second_phone(api):
    email, first = signup(api)
    sync(api, first["token"], payment())
    second = api.post("/auth/login", json={"email": email, "password": PASSWORD}).json()
    assert sync(api, second["token"])["changes"] == [payment()]


def test_users_cannot_see_or_change_each_other(api):
    _, a = signup(api)
    _, b = signup(api)
    sync(api, a["token"], payment(payee="mine"))
    assert sync(api, b["token"])["changes"] == []
    sync(api, b["token"], payment(payee="theirs", updated_ms=NOW))
    assert sync(api, a["token"])["changes"][0]["payee"] == "mine"


def test_newest_edit_wins_and_repeats_are_safe(api):
    _, me = signup(api)
    edit = payment(category="Travel", updated_ms=NOW - 1000)
    since = sync(api, me["token"], edit)["since"]
    late = sync(api, me["token"], payment(), edit, since=since)
    assert late["changes"] == []
    assert sync(api, me["token"])["changes"] == [edit]
    newest = payment(category="Rent", updated_ms=NOW - 500)
    # Both edits of one payment in the same request.
    sync(api, me["token"], newest, edit)
    assert sync(api, me["token"])["changes"] == [newest]


def test_wrong_clock_does_not_win_forever(api):
    _, me = signup(api)
    sync(api, me["token"], payment(updated_ms=NOW + 10**10))
    time.sleep(0.01)
    fixed = payment(category="Bills", updated_ms=int(time.time() * 1000))
    sync(api, me["token"], fixed)
    assert sync(api, me["token"])["changes"] == [fixed]


def test_deleting_a_payment_erases_its_details(api):
    _, me = signup(api)
    since = sync(api, me["token"], payment())["since"]
    gone = sync(api, me["token"], payment(deleted=True, updated_ms=NOW), since=since)
    assert [c["deleted"] for c in gone["changes"]] == [True]
    assert "swiggy" not in str(gone) and "24000" not in str(gone)


def test_long_history_comes_in_pages(api):
    _, me = signup(api)
    ids = [f"p{i}" for i in range(1200)]
    for start in range(0, 1200, 500):
        sync(api, me["token"], *[payment(i) for i in ids[start : start + 500]])
    seen, since, more = [], 0, True
    while more:
        page = sync(api, me["token"], since=since)
        seen += [c["id"] for c in page["changes"]]
        since, more = page["since"], page["more"]
    assert sorted(seen) == sorted(ids)


def test_two_phones_at_once_lose_nothing(api):
    _, me = signup(api)
    with ThreadPoolExecutor(8) as pool:
        list(pool.map(lambda i: sync(api, me["token"], payment(f"p{i}")), range(24)))
    assert len(sync(api, me["token"])["changes"]) == 24
    seqs = sql(
        "SELECT p.seq FROM payments p JOIN sessions s USING (user_id) WHERE token_hash = %s",
        main.digest(me["token"]),
    )
    assert len(set(seqs)) == 24


@pytest.mark.parametrize(
    "wrong",
    [
        {"raw": "Sent Rs.240 from Kotak Bank"},
        {"account": "123456789012"},
        {"amount_paise": -1},
        {"amount_paise": 2**60},
        {"amount_paise": 10.5},
        {"payee": "a\x00b"},
        {"payee": "a" * 201},
        {"id": ""},
        {"at_ms": 10**18},
    ],
)
def test_refuses_what_it_should_not_store(api, wrong):
    _, me = signup(api)
    reply = api.post(
        "/sync", json={"changes": [payment(**wrong)]}, headers=bearer(me["token"])
    )
    assert reply.status_code == 422
    assert sync(api, me["token"])["changes"] == []


def test_keeps_large_amounts_and_hindi_exact(api):
    _, me = signup(api)
    big = payment(amount_paise=900_000_000_000_001, payee="राम ₹ '; DROP TABLE users;--")
    assert sync(api, me["token"], big)["changes"] == [big]


def test_refuses_too_many_changes(api):
    _, me = signup(api)
    reply = api.post(
        "/sync",
        json={"changes": [payment(f"p{i}") for i in range(501)]},
        headers=bearer(me["token"]),
    )
    assert reply.status_code == 422


def test_backup_has_a_size_limit(api, monkeypatch):
    monkeypatch.setattr(main, "MOST_PAYMENTS", 2)
    _, me = signup(api)
    sync(api, me["token"], payment("a"), payment("b"))
    reply = api.post(
        "/sync", json={"changes": [payment("c")]}, headers=bearer(me["token"])
    )
    assert reply.status_code == 413
    assert len(sync(api, me["token"])["changes"]) == 2


def test_logout(api):
    _, me = signup(api)
    assert api.post("/auth/logout", headers=bearer(me["token"])).status_code == 204
    assert api.post("/sync", json={}, headers=bearer(me["token"])).status_code == 401


def test_expired_login(api):
    _, me = signup(api)
    sql(
        "UPDATE sessions SET expires_at = now() WHERE token_hash = %s RETURNING 1",
        main.digest(me["token"]),
    )
    assert api.post("/sync", json={}, headers=bearer(me["token"])).status_code == 401


def test_recovery_code_resets_the_password_once(api):
    email, me = signup(api)
    sync(api, me["token"], payment())
    body = {"email": email, "new_password": "a new password"}
    wrong = api.post("/auth/reset", json=body | {"recovery_code": "AAAAA-BBBBB"})
    assert wrong.status_code == 401
    typed = me["recovery_code"].lower().replace("-", " ")
    good = api.post("/auth/reset", json=body | {"recovery_code": typed})
    assert good.status_code == 200
    assert sync(api, good.json()["token"])["changes"] == [payment()]
    # The old login, password and code all stop working.
    assert api.post("/sync", json={}, headers=bearer(me["token"])).status_code == 401
    old = api.post("/auth/login", json={"email": email, "password": PASSWORD})
    assert old.status_code == 401
    assert api.post("/auth/reset", json=body | {"recovery_code": typed}).status_code == 401


def test_password_guessing_is_stopped(api):
    email, _ = signup(api)
    guess = {"email": email, "password": "wrong password"}
    codes = [api.post("/auth/login", json=guess).status_code for _ in range(11)]
    assert codes[0] == 401 and codes[-1] == 429


def test_delete_account_erases_everything(api):
    email, me = signup(api)
    sync(api, me["token"], payment())
    [(user_id,)] = sql("SELECT id FROM users WHERE email = %s", email)
    delete = lambda p: api.post(  # noqa: E731
        "/account/delete", json={"password": p}, headers=bearer(me["token"])
    )
    assert delete("wrong password").status_code == 403
    assert delete(PASSWORD).status_code == 204
    for table in ("payments", "sessions"):
        assert sql(f"SELECT 1 FROM {table} WHERE user_id = %s", user_id) == []
    assert sql("SELECT 1 FROM users WHERE id = %s", user_id) == []


def test_database_down_says_try_again(api, monkeypatch):
    monkeypatch.setenv("DATABASE_URL", "postgresql://x:x@127.0.0.1:1/x")
    assert api.get("/health").status_code == 503


FIGURES = {
    "today": "29 December 2026",
    "monthly_budget": 32000,
    "months": [
        {
            "month": "December 2026",
            "in_progress": True,
            "spent": 1284.5,
            "received": 0,
            "categories": {"Food": 1284.5},
            "paid_most_to": [{"name": "swiggy", "total": 1284.5, "times": 2}],
            "largest_payments": [
                {"name": "swiggy", "amount": 900, "day": 3, "category": "Food"}
            ],
        }
    ],
}


@pytest.fixture
def model(monkeypatch):
    """Stands in for OpenRouter and keeps what it was sent."""
    seen = []

    def send(body, key, seconds):
        seen.append(body)
        text = '{"1": "Groceries"}' if "number" in str(body) else "₹1,284.50 on food."
        return {"choices": [{"message": {"content": text}}]}

    monkeypatch.setattr(main.ai, "send", send)
    monkeypatch.setenv("OPENROUTER_API_KEY", "test")
    return seen


def test_ai_answers_a_question(api, model):
    email, user = signup(api)
    body = {"question": "How much on food?", "figures": FIGURES}
    reply = api.post("/ai/ask", json=body, headers=bearer(user["token"]))
    assert reply.json() == {"answer": "₹1,284.50 on food."}
    assert "swiggy" in str(model[0]) and email not in str(model[0])

    reply = api.post(
        "/ai/categories",
        json={"names": ["Ramesh Stores"]},
        headers=bearer(user["token"]),
    )
    assert reply.json() == {"categories": {"Ramesh Stores": "Groceries"}}


def test_ai_needs_a_login_and_refuses_message_text(api, model):
    body = {"question": "Hi", "figures": FIGURES}
    assert api.post("/ai/ask", json=body).status_code == 401
    token = signup(api)[1]["token"]
    for wrong in (
        body | {"sms": "Sent Rs.240"},
        body | {"question": " "},
        body | {"question": "a" * 301},
        body | {"figures": FIGURES | {"account": "1234"}},
    ):
        reply = api.post("/ai/ask", json=wrong, headers=bearer(token))
        assert reply.status_code == 422
    assert model == []


def test_ai_has_a_daily_limit(api, model):
    token = signup(api)[1]["token"]
    body = {"question": "Hi", "figures": FIGURES}
    codes = [
        api.post("/ai/ask", json=body, headers=bearer(token)).status_code
        for _ in range(main.AI_A_DAY + 1)
    ]
    assert codes == [200] * main.AI_A_DAY + [429]
    # The backup is not affected.
    sync(api, token, payment())


def test_ai_says_when_it_is_off(api, monkeypatch):
    monkeypatch.delenv("OPENROUTER_API_KEY", raising=False)
    monkeypatch.delenv("open_router_api_key", raising=False)
    token = signup(api)[1]["token"]
    body = {"question": "Hi", "figures": FIGURES}
    reply = api.post("/ai/ask", json=body, headers=bearer(token))
    assert reply.status_code == 503
    assert "not switched on" in reply.json()["detail"]
