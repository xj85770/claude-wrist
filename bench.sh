#!/usr/bin/env bash
# bench.sh — profile request latency for claude-wrist at http://127.0.0.1:7861
# Usage: ./bench.sh
set -euo pipefail

BASE_URL="http://127.0.0.1:7861"
TOKEN_FILE="$(dirname "$0")/.token"
PROMPT="reply with only the single word OK"
COLD_RUNS=5
WARM_RUNS=5

# ── helpers ──────────────────────────────────────────────────────────────────
monotonic() { python3 -c "import time; print(time.monotonic())"; }

bc_div() {
    python3 -c "print(round($1 / $2, 3))"
}

py_stats() {
    # receives newline-separated floats on stdin, prints avg p50 p95 min max
    python3 -c "
import sys, statistics
vals = [float(l) for l in sys.stdin.read().strip().splitlines() if l]
vals.sort()
n = len(vals)
def pct(p):
    idx = min(int(p/100.0 * n + 0.5), n-1)
    return round(vals[idx], 3)
avg = round(statistics.mean(vals), 3)
p50 = pct(50)
p95 = pct(95)
mn  = round(vals[0], 3)
mx  = round(vals[-1], 3)
print(f'{avg} {p50} {p95} {mn} {mx}')
"
}

# ── pre-flight ────────────────────────────────────────────────────────────────
if [[ ! -f "$TOKEN_FILE" ]]; then
    echo "ERROR: token file not found at $TOKEN_FILE" >&2
    exit 1
fi
TOKEN="$(cat "$TOKEN_FILE" | tr -d '[:space:]')"

echo "claude-wrist bench — $(date)"
echo "Target : $BASE_URL"
echo "Token  : ${TOKEN:0:8}…"
echo ""

# verify server is up
STATUS_CODE=$(curl -s -o /dev/null -w "%{http_code}" "$BASE_URL/status")
if [[ "$STATUS_CODE" != "200" ]]; then
    echo "ERROR: server returned $STATUS_CODE on /status — is it running?" >&2
    exit 1
fi
echo "Server /status OK"
echo ""

# ── results storage ───────────────────────────────────────────────────────────
declare -a ALL_LATENCIES
declare -a ALL_MODES
declare -a ALL_RUNS
declare -a ALL_HTTP_CODES
FAILED=0

# ── run helper ────────────────────────────────────────────────────────────────
run_request() {
    local run_num="$1"
    local new_session="$2"   # true | false
    local mode="$3"          # cold | warm

    local payload
    payload=$(python3 -c "
import json, sys
print(json.dumps({'prompt': sys.argv[1], 'new_session': sys.argv[2] == 'true'}))
" "$PROMPT" "$new_session")

    local t_start t_end latency
    t_start=$(monotonic)

    local response http_code body
    response=$(curl -s -w "\n__HTTP_CODE__:%{http_code}" \
        -X POST "$BASE_URL/ask" \
        -H "Authorization: Bearer $TOKEN" \
        -H "Content-Type: application/json" \
        -d "$payload" \
        --max-time 180)

    t_end=$(monotonic)
    latency=$(python3 -c "print(round($t_end - $t_start, 3))")

    http_code=$(echo "$response" | grep '__HTTP_CODE__:' | sed 's/__HTTP_CODE__://')
    body=$(echo "$response" | grep -v '__HTTP_CODE__:')

    ALL_RUNS+=("$run_num")
    ALL_MODES+=("$mode")
    ALL_LATENCIES+=("$latency")
    ALL_HTTP_CODES+=("$http_code")

    local status_icon="✓"
    if [[ "$http_code" != "200" ]]; then
        status_icon="✗"
        FAILED=$((FAILED + 1))
        echo "  [${status_icon}] Run $run_num | $mode | HTTP $http_code | ${latency}s | ERROR: $body"
    else
        local reply
        reply=$(echo "$body" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d.get('reply','').strip()[:40])" 2>/dev/null || echo "?")
        echo "  [${status_icon}] Run $run_num | $mode | HTTP $http_code | ${latency}s | reply: $reply"
    fi
}

# ── cold runs (new_session: true) ─────────────────────────────────────────────
echo "=== Cold runs (new_session: true) ==="
for i in $(seq 1 $COLD_RUNS); do
    run_request "$i" "true" "cold"
done

echo ""
echo "=== Warm runs (new_session: false) ==="
for i in $(seq 1 $WARM_RUNS); do
    local_run=$((COLD_RUNS + i))
    run_request "$local_run" "false" "warm"
done

# ── results table ─────────────────────────────────────────────────────────────
echo ""
echo "┌─────┬───────┬──────────────┐"
printf "│ %-3s │ %-5s │ %-12s │\n" "Run" "Mode" "Latency (s)"
echo "├─────┼───────┼──────────────┤"
for i in "${!ALL_RUNS[@]}"; do
    status=""
    [[ "${ALL_HTTP_CODES[$i]}" != "200" ]] && status=" FAIL"
    printf "│ %-3s │ %-5s │ %-12s │\n" \
        "${ALL_RUNS[$i]}" "${ALL_MODES[$i]}" "${ALL_LATENCIES[$i]}${status}"
done
echo "└─────┴───────┴──────────────┘"

# ── per-mode stats ────────────────────────────────────────────────────────────
cold_vals=""
warm_vals=""
for i in "${!ALL_MODES[@]}"; do
    if [[ "${ALL_MODES[$i]}" == "cold" ]]; then
        cold_vals+="${ALL_LATENCIES[$i]}"$'\n'
    else
        warm_vals+="${ALL_LATENCIES[$i]}"$'\n'
    fi
done

echo ""
echo "=== Summary ==="

cold_stats=$(echo "$cold_vals" | py_stats)
warm_stats=$(echo "$warm_vals" | py_stats)

read -r c_avg c_p50 c_p95 c_min c_max <<< "$cold_stats"
read -r w_avg w_p50 w_p95 w_min w_max <<< "$warm_stats"

all_vals="${cold_vals}${warm_vals}"
all_stats=$(echo "$all_vals" | py_stats)
read -r a_avg a_p50 a_p95 a_min a_max <<< "$all_stats"

printf "%-10s  %8s  %8s  %8s  %8s  %8s\n" "Mode" "Avg(s)" "p50(s)" "p95(s)" "Min(s)" "Max(s)"
printf "%-10s  %8s  %8s  %8s  %8s  %8s\n" "----------" "--------" "--------" "--------" "--------" "--------"
printf "%-10s  %8s  %8s  %8s  %8s  %8s\n" "cold" "$c_avg" "$c_p50" "$c_p95" "$c_min" "$c_max"
printf "%-10s  %8s  %8s  %8s  %8s  %8s\n" "warm" "$w_avg" "$w_p50" "$w_p95" "$w_min" "$w_max"
printf "%-10s  %8s  %8s  %8s  %8s  %8s\n" "overall" "$a_avg" "$a_p50" "$a_p95" "$a_min" "$a_max"

# ── bottleneck diagnosis ───────────────────────────────────────────────────────
echo ""
echo "=== Bottleneck Analysis ==="
python3 -c "
import sys
cold, warm = float(sys.argv[1]), float(sys.argv[2])
diff = cold - warm
ratio = cold / warm if warm > 0 else 0
print(f'  Cold avg : {cold:.3f}s')
print(f'  Warm avg : {warm:.3f}s')
print(f'  Delta    : {diff:+.3f}s  (ratio cold/warm = {ratio:.2f}x)')
print()
if diff > 2.0 and ratio > 1.5:
    print('  VERDICT: Cold-start overhead dominates.')
    print('  Claude CLI startup / session init is the bottleneck, not LLM inference.')
    print('  Warm requests are meaningfully faster -- keep sessions alive when possible.')
elif diff > 0.5 and ratio > 1.1:
    print('  VERDICT: Moderate cold-start overhead detected.')
    print('  Some Claude CLI startup cost, but LLM inference is also a factor.')
else:
    print('  VERDICT: Cold ≈ warm — LLM inference is the bottleneck.')
    print('  Claude CLI session init adds minimal overhead; model latency dominates.')
" "$c_avg" "$w_avg"

# ── exit code ─────────────────────────────────────────────────────────────────
echo ""
if [[ "$FAILED" -gt 0 ]]; then
    echo "WARNING: $FAILED request(s) failed. Partial results above." >&2
    exit 1
fi
echo "All $((COLD_RUNS + WARM_RUNS)) requests succeeded."
