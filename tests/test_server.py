"""Tests for claude-wrist server.py (FastAPI app).

server.py reads TOKEN from .token at import time — we patch server.TOKEN
before the TestClient is constructed so no real .token file is needed in CI.
"""
import subprocess
import types
import pytest

# Patch TOKEN before importing app so the module-level Path.read_text()
# has already run; we overwrite the resolved value in each fixture.
import server  # noqa: E402 — must come after sys.path is set by pytest

from fastapi.testclient import TestClient  # noqa: E402

VALID_TOKEN = "test-token-123"


@pytest.fixture(autouse=True)
def patch_token(monkeypatch):
    """Every test gets a known TOKEN so we don't need a real .token file."""
    monkeypatch.setattr(server, "TOKEN", VALID_TOKEN)


@pytest.fixture()
def client():
    return TestClient(server.app)


def _fake_run_ok(args, **kwargs):
    return subprocess.CompletedProcess(args=args, returncode=0, stdout="HELLO", stderr="")


def _fake_run_err(args, **kwargs):
    return subprocess.CompletedProcess(args=args, returncode=1, stdout="", stderr="boom")


def _fake_run_timeout(args, **kwargs):
    raise subprocess.TimeoutExpired(cmd=args, timeout=120)


# ---------------------------------------------------------------------------
# 1. GET /status
# ---------------------------------------------------------------------------

def test_status_ok(client):
    r = client.get("/status")
    assert r.status_code == 200
    body = r.json()
    assert body["ok"] is True
    assert body["claude_bin"]  # non-empty string


# ---------------------------------------------------------------------------
# 2-4. Auth rejection cases
# ---------------------------------------------------------------------------

def test_ask_no_auth(client, monkeypatch):
    monkeypatch.setattr("server.subprocess.run", _fake_run_ok)
    r = client.post("/ask", json={"prompt": "hello"})
    assert r.status_code == 401


def test_ask_wrong_token(client, monkeypatch):
    monkeypatch.setattr("server.subprocess.run", _fake_run_ok)
    r = client.post("/ask", json={"prompt": "hello"},
                    headers={"Authorization": "Bearer wrong"})
    assert r.status_code == 401


def test_ask_malformed_auth_header(client, monkeypatch):
    monkeypatch.setattr("server.subprocess.run", _fake_run_ok)
    r = client.post("/ask", json={"prompt": "hello"},
                    headers={"Authorization": "NotBearer foo"})
    assert r.status_code == 401


# ---------------------------------------------------------------------------
# 5. Happy path — valid token, mocked subprocess
# ---------------------------------------------------------------------------

def test_ask_valid_mocked(client, monkeypatch):
    monkeypatch.setattr("server.subprocess.run", _fake_run_ok)
    r = client.post("/ask", json={"prompt": "hi"},
                    headers={"Authorization": f"Bearer {VALID_TOKEN}"})
    assert r.status_code == 200
    body = r.json()
    assert body["reply"] == "HELLO"
    assert isinstance(body["duration_s"], float)


# ---------------------------------------------------------------------------
# 6. Claude exits non-zero → 500
# ---------------------------------------------------------------------------

def test_ask_claude_error(client, monkeypatch):
    monkeypatch.setattr("server.subprocess.run", _fake_run_err)
    r = client.post("/ask", json={"prompt": "hi"},
                    headers={"Authorization": f"Bearer {VALID_TOKEN}"})
    assert r.status_code == 500
    assert "boom" in r.json()["detail"]


# ---------------------------------------------------------------------------
# 7. Timeout → 504
# ---------------------------------------------------------------------------

def test_ask_timeout(client, monkeypatch):
    monkeypatch.setattr("server.subprocess.run", _fake_run_timeout)
    r = client.post("/ask", json={"prompt": "hi"},
                    headers={"Authorization": f"Bearer {VALID_TOKEN}"})
    assert r.status_code == 504


# ---------------------------------------------------------------------------
# 8. --continue present when new_session=False (default)
# ---------------------------------------------------------------------------

def test_ask_continue_flag_default(client, monkeypatch):
    captured = {}

    def fake_run(args, **kwargs):
        captured["args"] = args
        return subprocess.CompletedProcess(args=args, returncode=0, stdout="OK", stderr="")

    monkeypatch.setattr("server.subprocess.run", fake_run)
    client.post("/ask", json={"prompt": "hi", "new_session": False},
                headers={"Authorization": f"Bearer {VALID_TOKEN}"})
    assert "--continue" in captured["args"]


# ---------------------------------------------------------------------------
# 9. --continue absent when new_session=True
# ---------------------------------------------------------------------------

def test_ask_no_continue_when_new_session(client, monkeypatch):
    captured = {}

    def fake_run(args, **kwargs):
        captured["args"] = args
        return subprocess.CompletedProcess(args=args, returncode=0, stdout="OK", stderr="")

    monkeypatch.setattr("server.subprocess.run", fake_run)
    client.post("/ask", json={"prompt": "hi", "new_session": True},
                headers={"Authorization": f"Bearer {VALID_TOKEN}"})
    assert "--continue" not in captured["args"]
