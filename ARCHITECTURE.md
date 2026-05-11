# claude-wrist Architecture

## Problem

Apple Watch Series 5 has no native LLM interface and the App Store route requires a paid Apple Developer account ($99/yr). claude-wrist sidesteps both constraints: a Siri Shortcut on the paired iPhone captures dictated text, POSTs it over LAN to a FastAPI server running on KingMe, invokes `claude -p --continue` as a subprocess, and speaks the reply back through the Watch speaker — zero Apple fees, no streaming required, works on any Watch that can trigger a Shortcut.

## Request Flow

```
[Apple Watch] --dictate--> [iPhone Shortcut] --HTTPS--> [KingMe LAN IP:7861/ask]
                                                                 |
                                                                 v
                                                         [FastAPI server.py]
                                                                 |
                                                                 v
                                                         [claude -p --continue]
                                                                 |
                                                                 v
                                                         [reply text]
                                                                 |
[Watch speaker] <--Speak Text-- [iPhone Shortcut] <--JSON-- [server.py]
```

## Components

| File | Language | Purpose | ~Lines |
|------|----------|---------|--------|
| `server.py` | Python 3.12 | FastAPI app; receives POST /ask, shells out to claude CLI, returns JSON | ~80 |
| `com.claude-wrist.plist` | XML (launchd) | Keeps server.py alive as a user LaunchAgent on KingMe | ~25 |
| `shortcut.json` | Shortcut DSL | iPhone Shortcut: dictate → POST → speak reply | n/a |
| `install.sh` | Bash | Copies plist, loads LaunchAgent, writes token to ~/.claude-wrist.env | ~40 |

## Security Model

- Every request must carry `Authorization: Bearer <TOKEN>` matching the value in `~/.claude-wrist.env`.
- Missing or wrong token → HTTP 401, request rejected before Claude is invoked.
- Server binds `0.0.0.0:7861`; exposure is limited to the home Wi-Fi network (trusted boundary).
- No TLS in v1 — LAN-only threat model; add a self-signed cert if the network boundary changes.

## Failure Modes

| Failure | Behavior |
|---------|----------|
| server.py crashes | launchd KeepAlive restarts it within seconds |
| Token mismatch | HTTP 401 returned; Shortcut shows "Unauthorized" alert |
| Claude CLI timeout (>30 s) | FastAPI returns HTTP 504; Shortcut speaks "Request timed out" |
| Watch off home Wi-Fi | Shortcut curl step fails; iOS shows network error |
| KingMe asleep / offline | Connection refused; Shortcut shows "Could not connect" |

## v1 Limits

- Request/response only — no streaming; full reply waits for claude subprocess to exit.
- No permission UI — prompts that require interactive approval will hang until timeout.
- Single concurrent request — no queue; parallel Watch taps will race.
- Context continuity via `--continue` only — no per-session thread management.
