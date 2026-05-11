# claude-wrist

Voice-driven Claude Code from Apple Watch Series 5, free forever.

## Architecture

- FastAPI server on KingMe wraps `claude -p --continue` behind a single auth-gated endpoint `POST /ask`.
- Apple Shortcut on watch dictates → POSTs → speaks the reply via TTS.
- No native app, no Xcode, no $99/yr.

## Run

Server auto-starts on login via launchd. Manual control:

```bash
# Stop
launchctl unload ~/Library/LaunchAgents/com.kingme.claude-wrist.plist
# Start
launchctl load ~/Library/LaunchAgents/com.kingme.claude-wrist.plist
# Status
launchctl list | grep claude-wrist
```

## Logs

```bash
~/code/claude-wrist/tail-log.sh
```

## Token rotation

```bash
python3 -c "import secrets; print(secrets.token_hex(32))" > ~/code/claude-wrist/.token
```

Then update the Bearer header in both Shortcuts on iPhone.

## Files

- `server.py` — FastAPI server
- `.token` — 64-char hex bearer token (chmod 600)
- `com.kingme.claude-wrist.plist` — launchd auto-start config
- `tail-log.sh` — log tail helper
- `SHORTCUT-SETUP.md` — step-by-step iPhone Shortcuts build guide

## Limitations

- Request/response only. No streaming. Long Claude replies (~30s+) feel slow.
- No permission UI on watch. Claude Code's interactive permission prompts block the server side; configure auto-allow in `~/.claude/settings.json` for safe tools, or use the deferred Phase 5 voice-permission path.
- Watch + Mac must be on the same Wi-Fi.
- Apple Watch Series 5 is at watchOS 10 floor; expect Apple to drop it in ~12 months.
