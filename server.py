"""Claude-on-Wrist — minimal HTTP server bridging watch dictation to Claude Code CLI."""
import os
import subprocess
import logging
import time
from pathlib import Path
from fastapi import FastAPI, Header, HTTPException
from pydantic import BaseModel

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger("claude-wrist")

TOKEN = Path(__file__).parent.joinpath(".token").read_text().strip()
CLAUDE_BIN = os.environ.get("CLAUDE_BIN", os.path.expanduser("~/.local/bin/claude"))
TIMEOUT_S = int(os.environ.get("CLAUDE_TIMEOUT_S", "120"))

app = FastAPI()


class AskRequest(BaseModel):
    prompt: str
    new_session: bool = False


class AskResponse(BaseModel):
    reply: str
    duration_s: float


def _check_auth(authorization: str | None) -> None:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing bearer token")
    if authorization[7:] != TOKEN:
        raise HTTPException(status_code=401, detail="Invalid token")


@app.get("/status")
def status():
    return {"ok": True, "claude_bin": CLAUDE_BIN}


@app.post("/ask", response_model=AskResponse)
def ask(req: AskRequest, authorization: str | None = Header(default=None)):
    _check_auth(authorization)
    t0 = time.monotonic()
    args = [CLAUDE_BIN, "-p", req.prompt]
    if not req.new_session:
        args.append("--continue")
    log.info("Running %s (prompt %d chars, new_session=%s)", CLAUDE_BIN, len(req.prompt), req.new_session)
    try:
        result = subprocess.run(
            args,
            capture_output=True,
            text=True,
            timeout=TIMEOUT_S,
        )
    except subprocess.TimeoutExpired:
        raise HTTPException(status_code=504, detail=f"Claude timed out after {TIMEOUT_S}s")
    if result.returncode != 0:
        log.warning("Claude exited %d: %s", result.returncode, result.stderr[:200])
        raise HTTPException(status_code=500, detail=f"Claude error: {result.stderr[:500]}")
    reply = result.stdout.strip()
    duration = time.monotonic() - t0
    log.info("Reply %d chars in %.1fs", len(reply), duration)
    return AskResponse(reply=reply, duration_s=duration)
