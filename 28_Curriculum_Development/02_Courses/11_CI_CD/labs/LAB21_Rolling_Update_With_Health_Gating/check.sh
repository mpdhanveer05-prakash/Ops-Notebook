#!/usr/bin/env bash
# C11-LAB21 check: rolling update under load, then a rollout that must stop at the first replica.
# Takes about 3 minutes. Needs Docker, curl, python3 and the k6 image (grafana/k6).
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab21}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
cd "$LAB_DIR" 2>/dev/null || { echo "FAIL no $LAB_DIR (run setup.sh)"; exit 1; }
[ -x rollout.sh ] && bash -n rollout.sh || { echo "FAIL rollout.sh missing, not executable or has a syntax error"; exit 1; }
version_of() { curl -fs "http://127.0.0.1:$1/version" | sed -n 's/.*"version": "\([^"]*\)".*/\1/p'; }
cid() { docker compose ps -q "$1"; }

# --- 1. migration: expand only ---
rm -f check.db
python3 migrate.py check.db --upto 2 >/dev/null
if python3 compat_test.py check.db | grep -q '^FAIL old\|^FAIL new'; then fail "after the expand migration the old and new versions must both work"; else pass "expand migration: old and new versions both work"; fi
python3 migrate.py check.db >/dev/null 2>&1 && fail "contract migration ran without --allow-contract" || pass "contract migration is refused by default"
rm -f check.db

# --- 2. good rollout under load ---
./run-k6.sh 70s > k6-check.log 2>&1 & K6=$!
sleep 3
if ./rollout.sh v2 > rollout-good.log 2>&1; then pass "rollout.sh v2 exited 0"; else fail "rollout.sh v2 failed (see rollout-good.log)"; fi
wait "$K6"; K6RC=$?
if [ "$K6RC" -eq 0 ]; then pass "k6 saw zero failed requests during the rollout"; else fail "k6 exit status $K6RC: some requests failed during the rollout (see k6-check.log)"; fi
for p in 3101 3102 3103; do
  [ "$(version_of "$p")" = "v2" ] && pass "replica on port $p runs v2" || fail "replica on port $p does not run v2"
done

# --- 3. bad rollout stops after the first replica ---
before2="$(cid api2)"; before3="$(cid api3)"
if ./rollout.sh v3-bad > rollout-bad.log 2>&1; then fail "rollout.sh v3-bad should exit non-zero"; else pass "rollout.sh v3-bad exited non-zero"; fi
[ "$(cid api2)" = "$before2" ] && [ "$(cid api3)" = "$before3" ] && pass "api2 and api3 were never touched" || fail "api2 or api3 was replaced by the bad rollout"
for p in 3101 3102 3103; do
  [ "$(version_of "$p")" = "v2" ] && pass "port $p still serves v2 after the failed rollout" || fail "port $p is not on v2 after the failed rollout"
done
code="$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/orders)"
[ "$code" = "200" ] && pass "service still answers 200 through NGINX" || fail "service answers $code through NGINX"

[ "$FAILS" -eq 0 ] && echo "ALL CHECKS PASSED" || echo "$FAILS check(s) failed"
exit $((FAILS > 0))
