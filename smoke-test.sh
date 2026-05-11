#!/usr/bin/env bash
# smoke-test.sh — full self-test against the claude-wrist local server
# Usage: ./smoke-test.sh
# Exit 0 if all tests pass, exit 1 if any fail.

BASE_URL="http://127.0.0.1:7861"
TOKEN_FILE="$(dirname "$0")/.token"
TOKEN="$(cat "$TOKEN_FILE")"
WRONG_TOKEN="deadbeef00000000000000000000000000000000000000000000000000000000"

PASS=0
FAIL=0

GREEN='\033[0;32m'
RED='\033[0;31m'
RESET='\033[0m'

pass() {
  local label="$1" elapsed="$2"
  echo -e "${GREEN}PASS${RESET}  $label  (${elapsed}ms)"
  PASS=$((PASS + 1))
}

fail() {
  local label="$1" elapsed="$2" reason="$3"
  echo -e "${RED}FAIL${RESET}  $label  (${elapsed}ms)  — $reason"
  FAIL=$((FAIL + 1))
}

ms_now() {
  python3 -c "import time; print(int(time.time()*1000))"
}

# curl_req <tmpfile> <curl-args...>
# Writes response body to tmpfile, prints HTTP status code to stdout.
curl_req() {
  local tmpfile="$1"; shift
  # -w appends status code on its own line after body
  curl -s -w '\n%{http_code}' "$@" | awk 'NR==1{body=$0; next} {prev=body; body=$0} END{print body > "/dev/stderr"; print prev}' \
    2>"$tmpfile"
  # cleaner: use -o for body, separate -w for code
  : # see below
}

# Simpler macOS-safe helper: write body to file, return code on stdout
do_curl() {
  local body_file="$1"; shift
  local tmp
  tmp=$(mktemp)
  # Write full response (body + \n + code) to tmp
  curl -s -w '\n%{http_code}' "$@" > "$tmp"
  # Last line = HTTP code
  local code
  code=$(tail -1 "$tmp")
  # Body = everything except last line — use python3 (avoids BSD head -n -1)
  python3 -c "
import sys
lines = open('$tmp').read().splitlines()
# last line is the status code, rest is body
print('\n'.join(lines[:-1]))
" > "$body_file"
  rm -f "$tmp"
  echo "$code"
}

BODY_FILE=$(mktemp)
cleanup() { rm -f "$BODY_FILE"; }
trap cleanup EXIT

# ─────────────────────────────────────────────
# Test 1: GET /status returns 200 + {"ok": true}
# ─────────────────────────────────────────────
LABEL="1. GET /status → 200 + {ok:true}"
T0=$(ms_now)
HTTP_CODE=$(do_curl "$BODY_FILE" "$BASE_URL/status")
BODY=$(cat "$BODY_FILE")
ELAPSED=$(($(ms_now) - T0))

if [[ "$HTTP_CODE" == "200" ]] && \
   echo "$BODY" | python3 -c "import sys,json; d=json.load(sys.stdin); assert d.get('ok') is True" 2>/dev/null; then
  pass "$LABEL" "$ELAPSED"
else
  fail "$LABEL" "$ELAPSED" "status=$HTTP_CODE body=$BODY"
fi

# ─────────────────────────────────────────────
# Test 2: POST /ask without auth returns 401
# ─────────────────────────────────────────────
LABEL="2. POST /ask (no auth) → 401"
T0=$(ms_now)
HTTP_CODE=$(do_curl "$BODY_FILE" -X POST "$BASE_URL/ask" \
  -H "Content-Type: application/json" \
  -d '{"prompt":"hello"}')
ELAPSED=$(($(ms_now) - T0))

if [[ "$HTTP_CODE" == "401" ]]; then
  pass "$LABEL" "$ELAPSED"
else
  fail "$LABEL" "$ELAPSED" "expected 401, got $HTTP_CODE body=$(cat "$BODY_FILE")"
fi

# ─────────────────────────────────────────────
# Test 3: POST /ask with wrong token returns 401
# ─────────────────────────────────────────────
LABEL="3. POST /ask (wrong token) → 401"
T0=$(ms_now)
HTTP_CODE=$(do_curl "$BODY_FILE" -X POST "$BASE_URL/ask" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $WRONG_TOKEN" \
  -d '{"prompt":"hello"}')
ELAPSED=$(($(ms_now) - T0))

if [[ "$HTTP_CODE" == "401" ]]; then
  pass "$LABEL" "$ELAPSED"
else
  fail "$LABEL" "$ELAPSED" "expected 401, got $HTTP_CODE body=$(cat "$BODY_FILE")"
fi

# ─────────────────────────────────────────────
# Test 4: POST /ask with correct token + new_session, verify PONG
# ─────────────────────────────────────────────
LABEL="4. POST /ask (auth, new_session) → 200 + reply contains PONG"
T0=$(ms_now)
HTTP_CODE=$(do_curl "$BODY_FILE" -X POST "$BASE_URL/ask" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $TOKEN" \
  -d '{"prompt":"say only the word PONG","new_session":true}')
BODY=$(cat "$BODY_FILE")
ELAPSED=$(($(ms_now) - T0))

REPLY=$(echo "$BODY" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('reply',''))" 2>/dev/null || true)

if [[ "$HTTP_CODE" == "200" ]] && echo "$REPLY" | grep -qi "PONG"; then
  pass "$LABEL" "$ELAPSED"
else
  fail "$LABEL" "$ELAPSED" "status=$HTTP_CODE reply=${REPLY:0:120}"
fi

# ─────────────────────────────────────────────
# Test 5: Continuity — send number, then recall it
# ─────────────────────────────────────────────
LABEL="5. POST /ask continuity → second reply contains 42"
T0=$(ms_now)

CODE1=$(do_curl "$BODY_FILE" -X POST "$BASE_URL/ask" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $TOKEN" \
  -d '{"prompt":"remember the number 42, say OK","new_session":true}')
BODY1=$(cat "$BODY_FILE")

if [[ "$CODE1" != "200" ]]; then
  ELAPSED=$(($(ms_now) - T0))
  fail "$LABEL" "$ELAPSED" "first message failed: status=$CODE1 body=$BODY1"
else
  # Extract session_id for continuity (if server returns one)
  SESSION_ID=$(echo "$BODY1" | python3 -c \
    "import sys,json; d=json.load(sys.stdin); print(d.get('session_id',''))" 2>/dev/null || true)

  if [[ -n "$SESSION_ID" ]]; then
    PAYLOAD=$(python3 -c \
      "import json; print(json.dumps({'prompt':'what number did i ask you to remember?','session_id':'$SESSION_ID'}))")
  else
    PAYLOAD='{"prompt":"what number did i ask you to remember?"}'
  fi

  CODE2=$(do_curl "$BODY_FILE" -X POST "$BASE_URL/ask" \
    -H "Content-Type: application/json" \
    -H "Authorization: Bearer $TOKEN" \
    -d "$PAYLOAD")
  BODY2=$(cat "$BODY_FILE")
  ELAPSED=$(($(ms_now) - T0))

  REPLY2=$(echo "$BODY2" | python3 -c \
    "import sys,json; d=json.load(sys.stdin); print(d.get('reply',''))" 2>/dev/null || true)

  if [[ "$CODE2" == "200" ]] && echo "$REPLY2" | grep -q "42"; then
    pass "$LABEL" "$ELAPSED"
  else
    fail "$LABEL" "$ELAPSED" "status=$CODE2 reply=${REPLY2:0:120}"
  fi
fi

# ─────────────────────────────────────────────
# Summary
# ─────────────────────────────────────────────
TOTAL=$((PASS + FAIL))
echo ""
echo "─────────────────────────────────────────────"
if [[ "$FAIL" -eq 0 ]]; then
  echo -e "${GREEN}ALL $TOTAL TESTS PASSED${RESET}"
  exit 0
else
  echo -e "${RED}$FAIL/$TOTAL TESTS FAILED${RESET}  ($PASS passed)"
  exit 1
fi
