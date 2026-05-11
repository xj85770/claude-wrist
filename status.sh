#!/usr/bin/env bash
# claude-wrist status dashboard

PROJ=/Users/kingme/code/claude-wrist

sep() { printf '%.0s─' {1..60}; echo; }
header() { echo; echo "┌─ $1"; sep; }

header "LaunchAgent"
launchctl list | grep claude-wrist || echo "  (not found in launchctl)"

header "Port :7861"
lsof -i :7861 -P -n 2>/dev/null | head -3 || echo "  (nothing bound)"

header "Server /status"
curl -s --max-time 2 http://127.0.0.1:7861/status 2>/dev/null || echo "  (unreachable)"
echo

header "LAN IP"
ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || echo "  (no IP found)"

header "Token (first 8 chars)"
if [[ -f "$PROJ/.token" ]]; then
  head -c 8 "$PROJ/.token"
  echo "...redacted..."
else
  echo "  (.token file missing)"
fi

header "Recent stdout (server.out.log)"
tail -5 "$PROJ/server.out.log" 2>/dev/null || echo "  (no log file)"

header "Recent stderr (server.err.log)"
tail -5 "$PROJ/server.err.log" 2>/dev/null || echo "  (no log file)"

header "Disk usage"
du -sh "$PROJ"

echo
sep
