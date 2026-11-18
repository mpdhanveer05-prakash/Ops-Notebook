#!/usr/bin/env bash
# C11-LAB23 check: analysis self-test, weighted split, a good canary that reaches 100%, a slow canary that is aborted early.
# Takes about 7 minutes. Needs Docker, curl, python3, the k6 and Prometheus images.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab23}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
cd "$LAB_DIR" 2>/dev/null || { echo "FAIL no $LAB_DIR (run setup.sh)"; exit 1; }
[ -x canary.sh ] && bash -n canary.sh || { echo "FAIL canary.sh missing, not executable or has a syntax error"; exit 1; }
served_by() { curl -fsi http://127.0.0.1:8080/version | tr -d '\r' | awk -F': ' 'tolower($1)=="x-served-by"{print $2}'; }
version() { curl -fs http://127.0.0.1:8080/version | sed -n 's/.*"version": "\([^"]*\)".*/\1/p'; }

python3 analyze.py --selftest | grep -q '^FAIL' && fail "analyze.py --selftest reports failures" || pass "analyze.py self-test"

RATE=80 K6_NAME=c11-k6 ./run-k6.sh 900s > k6.log 2>&1 &
sleep 25

# --- weighted split ---
./canary.sh start v2 > /dev/null 2>&1 && ./canary.sh weight 25 > /dev/null 2>&1
n=0; for _ in $(seq 1 200); do [ "$(served_by)" = "canary" ] && n=$((n + 1)); done
if [ "$n" -ge 30 ] && [ "$n" -le 70 ]; then pass "weight 25 sends about a quarter of requests to the canary ($n of 200)"; else fail "weight 25 sent $n of 200 requests to the canary (expected 30 to 70)"; fi
./canary.sh abort > /dev/null 2>&1
[ "$(served_by)" = "stable" ] && pass "abort returns all traffic to stable" || fail "after abort the canary still serves traffic"

# --- good release ---
if ./canary.sh release v2 > canary-good.log 2>&1; then pass "release of v2 exited 0"; else fail "release of v2 failed (canary-good.log)"; fi
grep -q 'step 100%' canary-good.log && pass "the canary went through every step to 100%" || fail "no step 100% in canary-good.log"
[ "$(version)" = "v2" ] && pass "after promotion everyone is on v2" || fail "after promotion the public version is $(version)"
[ "$(served_by)" = "stable" ] && pass "promoted version runs as stable; canary stopped" || fail "traffic is not on stable after promotion"

# --- slow release ---
if ./canary.sh release v3-slow > canary-bad.log 2>&1; then fail "release of v3-slow should have exited non-zero"; else pass "release of v3-slow exited non-zero"; fi
grep -Eq 'ABORT at step (5|25)%' canary-bad.log && pass "abort happened at 5% or 25%, before 50%" || fail "no early ABORT line in canary-bad.log"
grep -q 'step 50%' canary-bad.log && fail "the bad canary reached 50%" || pass "the bad canary never reached 50%"
bad=0; for _ in $(seq 1 20); do [ "$(version)" = "v2" ] || bad=$((bad + 1)); done
[ "$bad" -eq 0 ] && pass "after the abort 20 of 20 requests are on stable v2" || fail "$bad of 20 requests were not on v2 after the abort"
series="$(curl -fs --get http://127.0.0.1:9090/api/v1/query --data-urlencode 'query=http_request_duration_seconds_count{track="canary"}' | grep -c '"track":"canary"')"
[ "$series" -ge 1 ] && pass "Prometheus holds the canary's metrics (evidence of the abort)" || fail "no canary series in Prometheus"

docker stop c11-k6 >/dev/null 2>&1
[ "$FAILS" -eq 0 ] && echo "ALL CHECKS PASSED" || echo "$FAILS check(s) failed"
exit $((FAILS > 0))
