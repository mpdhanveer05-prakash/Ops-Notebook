#!/usr/bin/env bash
# C16-LAB14 check: validates results-async.txt, results-sync.txt and comparison.md (from either the Compose or the simulation path).
# It checks the content is plausible; it cannot prove you ran Compose. PASS/FAIL lines; non-zero exit on any failure.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab14}"
rc=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; rc=1; }
val() { awk -F= -v k="$2" '$1==k {print $2}' "$1" 2>/dev/null | head -n1; }
for m in async sync; do
  f="$LAB_DIR/results-$m.txt"
  if [ ! -f "$f" ]; then fail "results-$m.txt not found in $LAB_DIR"; continue; fi
  [ "$(val "$f" MODE)" = "$m" ] && pass "results-$m.txt declares MODE=$m" || fail "results-$m.txt must contain MODE=$m"
  l=$(val "$f" LOST_ORDERS); case "$l" in ''|*[!0-9]*) fail "results-$m.txt: LOST_ORDERS must be a whole number";; *) pass "results-$m.txt: LOST_ORDERS=$l";; esac
  s=$(val "$f" FAILOVER_SECONDS)
  if awk -v s="$s" 'BEGIN { exit !(s ~ /^[0-9]+(\.[0-9]+)?$/ && s + 0 > 0) }'; then pass "results-$m.txt: FAILOVER_SECONDS=$s"; else fail "results-$m.txt: FAILOVER_SECONDS must be a positive number"; fi
  case "$(val "$f" SOURCE)" in compose|simulation) pass "results-$m.txt: SOURCE is declared";; *) fail "results-$m.txt: SOURCE must be compose or simulation";; esac
done
if [ -f "$LAB_DIR/results-sync.txt" ]; then
  [ "$(val "$LAB_DIR/results-sync.txt" LOST_ORDERS)" = "0" ] && pass "synchronous mode lost 0 acknowledged orders" || fail "synchronous mode must show LOST_ORDERS=0 (an acknowledged order exists on the standby)"
fi
C="$LAB_DIR/comparison.md"
if [ -f "$C" ]; then
  for h in Measured "Managed service promise" Conclusion; do grep -qi "^## *$h" "$C" && pass "comparison.md has '$h'" || fail "comparison.md lacks '## $h'"; done
  grep -qiE 'RPO' "$C" && grep -qiE 'RTO' "$C" && pass "comparison.md uses RPO and RTO" || fail "comparison.md must discuss RPO and RTO"
else fail "comparison.md not found in $LAB_DIR"; fi
exit $rc
