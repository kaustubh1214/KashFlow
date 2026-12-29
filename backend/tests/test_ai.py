"""The AI part without the internet: a small server stands in for OpenRouter."""

import json
import threading
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

import pytest

import ai


@pytest.fixture
def router(monkeypatch):
    """Answers each request with the next of [router.replies]."""

    class Handler(BaseHTTPRequestHandler):
        def do_POST(self):
            body = self.rfile.read(int(self.headers["Content-Length"]))
            server.seen.append((json.loads(body), self.headers["Authorization"]))
            status, text = server.replies.pop(0)
            self.send_response(status)
            self.end_headers()
            try:
                if status == 200 and text is None:
                    for _ in range(30):  # Thinking for longer than allowed.
                        self.wfile.write(b" \n")
                        self.wfile.flush()
                        time.sleep(0.1)
                    text = "too late"
                reply = {"choices": [{"message": {"content": text}}]}
                self.wfile.write(json.dumps(reply).encode())
            except OSError:
                pass

        def log_message(self, *_):
            pass

    server = HTTPServer(("127.0.0.1", 0), Handler)
    server.seen, server.replies = [], []
    threading.Thread(target=server.serve_forever, daemon=True).start()
    monkeypatch.setattr(ai, "URL", f"http://127.0.0.1:{server.server_port}/")
    monkeypatch.setenv("OPENROUTER_API_KEY", " test-key\n")
    yield server
    server.shutdown()


def test_only_free_models_can_be_used():
    # The app stops waiting after 70 seconds.
    assert sum(seconds for seconds, _ in ai.ROUNDS) <= 60
    for _, choice in ai.ROUNDS:
        assert len(choice["models"]) <= 3
        for model in choice["models"]:
            assert model.endswith(":free") or model == "openrouter/free"


def test_whole_rupees_have_no_decimals():
    figures = {"months": [{"spent": 945.0, "categories": {"Food": 12.5}}], "x": None}
    assert ai._plain(figures) == figures
    assert json.dumps(ai._plain(figures)) == (
        '{"months": [{"spent": 945, "categories": {"Food": 12.5}}], "x": null}'
    )


def test_answer(router):
    router.replies = [(200, "**Rent** took the most, ₹14,000. \U0001f3e0\n* Food: ₹900")]
    earlier = [{"question": "Hi", "answer": "Hello"}]
    text = ai.answer("Where did it go?", {"months": []}, earlier)
    assert text == "Rent took the most, ₹14,000.\n• Food: ₹900"
    body, key = router.seen[0]
    assert key == "Bearer test-key"
    assert body["provider"] == {"data_collection": "deny"}
    assert [m["role"] for m in body["messages"]] == [
        "system", "user", "user", "assistant", "user",
    ]  # fmt: skip


@pytest.mark.parametrize("bad", [(429, "busy"), (404, "gone"), (200, ""), (200, None)])
def test_moves_on_when_a_round_fails(router, monkeypatch, bad):
    monkeypatch.setattr(ai, "ROUNDS", [(0.5, choice) for _, choice in ai.ROUNDS])
    router.replies = [bad, (200, "Fine")]
    assert ai.answer("?", {}, []) == "Fine"
    assert len(router.seen) == 2


def test_says_so_when_nothing_answers(router):
    router.replies = [(500, ""), (429, ""), (404, "")]
    with pytest.raises(ai.Unavailable, match="busy"):
        ai.answer("?", {}, [])


def test_off_without_a_key(router, monkeypatch):
    monkeypatch.delenv("OPENROUTER_API_KEY")
    monkeypatch.delenv("open_router_api_key", raising=False)
    with pytest.raises(ai.Unavailable, match="not switched on"):
        ai.answer("?", {}, [])
    assert router.seen == []
    # The name it has on Vercel.
    monkeypatch.setenv("open_router_api_key", "k")
    router.replies = [(200, "Fine")]
    assert ai.answer("?", {}, []) == "Fine"


def test_sort_keeps_only_real_categories(router):
    router.replies = [
        (200, "I can't"),
        (200, '```json\n{"1": "Groceries", "2": "Friends", "3": "Travel", "9": "Food"}```'),
    ]
    names = ["Ramesh Stores", "Asha", "Ola"]
    assert ai.sort(names) == {"Ramesh Stores": "Groceries", "Ola": "Travel"}
