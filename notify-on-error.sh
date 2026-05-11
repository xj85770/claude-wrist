#!/usr/bin/env bash
# notify-on-error.sh — watchdog that tails claude-wrist logs and fires macOS
# notifications on significant errors. Rate-limited to one notification per 30s.
# Usage: ./notify-on-error.sh
# Launch in a separate terminal or wire into launchd.

set -euo pipefail

OUT_LOG="/Users/kingme/code/claude-wrist/server.out.log"
ERR_LOG="/Users/kingme/code/claude-wrist/server.err.log"

RATE_LIMIT=30          # seconds between notifications
last_notification_time=0

send_notification() {
    local line="$1"
    local now
    now=$(date +%s)

    if (( now - last_notification_time >= RATE_LIMIT )); then
        # Truncate to 80 chars and escape any double-quotes for AppleScript
        local message
        message=$(printf '%s' "$line" | cut -c1-80 | sed 's/"/\\"/g')

        osascript -e "display notification \"${message}\" with title \"claude-wrist\" sound name \"Glass\""

        last_notification_time=$now
    fi
}

# Pattern: any line containing one of these strings triggers a notification.
PATTERN='ERROR|Traceback|HTTPException|Failed|Connection refused|500|504'

echo "[notify-on-error] Watching:"
echo "  $OUT_LOG"
echo "  $ERR_LOG"
echo "[notify-on-error] Filter: $PATTERN"
echo "[notify-on-error] Rate limit: ${RATE_LIMIT}s between notifications"
echo "[notify-on-error] Started at $(date)"

tail -F "$OUT_LOG" "$ERR_LOG" 2>/dev/null | \
while IFS= read -r line; do
    if printf '%s' "$line" | grep -qE "$PATTERN"; then
        send_notification "$line"
    fi
done
