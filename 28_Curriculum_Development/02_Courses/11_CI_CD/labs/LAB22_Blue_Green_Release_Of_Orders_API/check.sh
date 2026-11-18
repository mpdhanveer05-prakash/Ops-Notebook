#!/usr/bin/env bash
# C11-LAB22 check: blue-green release and rollback under k6 load, and a bad build that must not be switched in.
# Takes about 3 minutes. Needs Docker, curl and the k6 image.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab22}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
cd "$LAB_DIR" 2>/dev/null || { echo "FAIL no $LAB_DIR (run setup.sh)"; exit 1; }
bash -n bluegreen.sh || { echo "FAIL bluegreen.sh has a syntax error"; exit 1; }
served() { curl -fsi http://127.0.0.1:8080/version | tr -d '\r' | awk -F': ' 'tolower($1)=="x-version"{v=$2} tolower($1)=="x-served-by"{s=$2} END{print v" "s}'; }

[ "$(served)" = "v1 blue" ] && pass "start state: blue serves v1" || fail "start state is not v1 on blue ($(served))"

./run-k6.sh 70s > k6-check.log 2>&1 & K6=$!
sleep 3
if ./bluegreen.sh release v2 > release.log 2>&1; then pass "release v2 exited 0"; else fail "release v2 failed (release.log)"; fi
[ "$(served)" = "v2 green" ] && pass "after the switch the public port serves v2 from green" || fail "after the switch the public port serves: $(served)"
[ "$(cat state/active)" = "green" ] && pass "active colour recorded as green" || fail "state/active is not green"
sleep 5
if ./bluegreen.sh rollback > rollback.log 2>&1; then pass "rollback exited 0"; else fail "rollback failed (rollback.log)"; fi
[ "$(served)" = "v1 blue" ] && pass "after rollback the public port serves v1 from blue" || fail "after rollback the public port serves: $(served)"
wait "$K6"; RC=$?
[ "$RC" -eq 0 ] && pass "k6: zero failed requests across the switch and the rollback" || fail "k6 exit status $RC: requests failed (k6-check.log)"

./bluegreen.sh release v3-bad > bad.log 2>&1 && fail "release of the bad build should have been refused" || pass "release of v3-bad exited non-zero"
grep -q 'REFUSING' bad.log && pass "the pipeline said it refused to switch" || fail "no REFUSING message in bad.log"
[ "$(served)" = "v1 blue" ] && pass "users still get v1 from blue after the refused release" || fail "public port serves: $(served)"
[ "$(wc -l < state/history.log)" -eq 2 ] && pass "history.log records exactly two switches" || fail "history.log should have 2 lines"

[ "$FAILS" -eq 0 ] && echo "ALL CHECKS PASSED" || echo "$FAILS check(s) failed"
exit $((FAILS > 0))
