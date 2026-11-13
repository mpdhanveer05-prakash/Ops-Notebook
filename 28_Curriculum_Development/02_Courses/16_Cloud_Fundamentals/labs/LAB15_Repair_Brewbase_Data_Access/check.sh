#!/usr/bin/env bash
# C16-LAB15 check: PASS/FAIL lines; exits non-zero on any failure. Fails right after setup.sh, passes after the three faults are fixed.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab15}"
PY=python3; python3 -c "import sys" >/dev/null 2>&1 || PY=python
rc=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; rc=1; }
[ -f "$LAB_DIR/config.env" ] || { fail "no lab folder at $LAB_DIR (run setup.sh)"; exit 1; }
cd "$LAB_DIR"
out=$("$PY" brewapp.py --config config.env --orders 50 --concurrency 50 2>&1); code=$?
if [ $code -eq 0 ] && grep -q 'RESULT placed=50 confirmed=50 pending=0 failed=0' <<<"$out"; then pass "50 orders reached CONFIRMED"; else fail "orders did not all reach CONFIRMED: $(grep RESULT <<<"$out" || tail -n 2 <<<"$out")"; fi
grep -q '^DB_SSLMODE=require' config.env && pass "database client uses TLS (sslmode=require)" || fail "config must use DB_SSLMODE=require"
if grep -q '^FAIL_DB_POOL_SIZE=' config.env; then fail "the FAIL_DB_POOL_SIZE failure switch is still set"; else pass "no failure switch left in config"; fi
size=$(awk -F= '/^DB_POOL_SIZE=/ {print $2}' config.env | tr -d '\r')
case "$size" in
  ''|*[!0-9]*) fail "DB_POOL_SIZE must be a number" ;;
  *) if [ "$size" -ge 2 ] && [ "$size" -le 15 ]; then pass "pool size $size is above 1 and below the database limit of 20 with headroom"; else fail "pool size $size must be between 2 and 15"; fi ;;
esac
code=$("$PY" -c "
import urllib.request, urllib.error
req = urllib.request.Request('http://127.0.0.1:9100/receipts-bucket/menu/not-allowed.png', data=b'x', method='PUT', headers={'X-Lab-Key': 'worker-key-1'})
try:
    print(urllib.request.urlopen(req, timeout=5).status)
except urllib.error.HTTPError as e:
    print(e.code)
")
code=$(echo "$code" | tr -d '\r')
[ "$code" = "403" ] && pass "least privilege kept: the worker still cannot write outside receipts/" || fail "worker could write outside receipts/ (HTTP $code); do not widen the policy"
if [ -f incident-note.md ]; then
  for h in Symptom Cause Fix Prevention; do grep -qi "^## *$h" incident-note.md && pass "incident note has '$h'" || fail "incident note lacks '## $h'"; done
else fail "incident-note.md not written yet"; fi
exit $rc
