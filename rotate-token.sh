#!/usr/bin/env bash
set -euo pipefail

TOKEN_FILE="/Users/kingme/code/claude-wrist/.token"
PLIST="$HOME/Library/LaunchAgents/com.kingme.claude-wrist.plist"
STATUS_URL="http://127.0.0.1:7861/status"

# 1. Generate new 64-char hex token
NEW_TOKEN=$(python3 -c "import secrets; print(secrets.token_hex(32))")

# 2. Write to .token with strict permissions
printf '%s' "$NEW_TOKEN" > "$TOKEN_FILE"
chmod 600 "$TOKEN_FILE"
echo "Token written to $TOKEN_FILE"

# 3. Reload launchd agent
echo "Reloading launchd agent..."
launchctl unload "$PLIST"
launchctl load "$PLIST"

# 4. Wait 2s, confirm server came back up
sleep 2
HTTP_STATUS=$(curl -s -o /dev/null -w "%{http_code}" "$STATUS_URL" || true)
if [[ "$HTTP_STATUS" == "200" || "$HTTP_STATUS" == "401" ]]; then
    echo "Server is up (HTTP $HTTP_STATUS at $STATUS_URL)"
else
    echo "WARNING: Server may not be up — got HTTP $HTTP_STATUS from $STATUS_URL" >&2
    echo "Check logs: tail /Users/kingme/code/claude-wrist/server.err.log" >&2
    exit 1
fi

# 5. Print the new token with instructions
echo ""
echo "================================================================"
echo "  NEW TOKEN ROTATED SUCCESSFULLY"
echo "================================================================"
echo ""
echo "  $NEW_TOKEN"
echo ""
echo "  Paste this into the Authorization Bearer header of"
echo "  BOTH Apple Shortcuts on your iPhone."
echo ""
echo "  Header format:  Authorization: Bearer <token>"
echo "================================================================"

exit 0
