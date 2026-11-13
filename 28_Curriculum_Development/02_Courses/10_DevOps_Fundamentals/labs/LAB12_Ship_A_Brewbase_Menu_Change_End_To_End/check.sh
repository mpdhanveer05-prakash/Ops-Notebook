#!/usr/bin/env bash
# C10-LAB12 check (local rehearsal): releases, a failed smoke check, a revert, recovery, computed times and a five-line note.
#   bash check.sh            check $C10_LAB12_DIR (default ~/c10-lab12)
#   bash check.sh --cleaned  confirm cleanup.sh removed the work folder
set -euo pipefail
base=${C10_LAB12_DIR:-$HOME/c10-lab12}
py=${PYTHON:-python3}; "$py" -c 'import sys' >/dev/null 2>&1 || py=python
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $base ]]; then echo "FAIL $base still exists"; exit 1; else echo "PASS $base is gone"; exit 0; fi
fi
[[ -d $base/brewbase-web/.git ]] || { echo "FAIL no repository at $base/brewbase-web (run setup.sh)"; exit 1; }
cd "$base/brewbase-web"
log=$base/deployments.log

n=$(grep -c ' DEPLOY ' "$log" || true)
if (( n >= 4 )); then pass "deployment log has $n deployments (initial release, a change, a faulty change, the recovery)"; else fail "expected at least 4 deployments in the log, found $n (initial + two changes + the revert)"; fi
if grep -q ' SMOKE .* FAIL' "$log"; then pass "the smoke check detected a faulty release"; else fail "no failed smoke check in the log; ship the faulty change"; fi
if awk '/ SMOKE .* FAIL/{f=1;next} f && / SMOKE .* OK/{ok=1} END{exit !ok}' "$log"; then pass "a later release passed the smoke check (recovery)"; else fail "no passing smoke check after the failure"; fi
if (( $(git log --format=%s | grep -c '^Revert' || true) > 0 )); then pass "history contains a revert commit"; else fail "no revert commit in history"; fi
if grep -q '"prize"' menu.json; then fail "menu.json on main still contains the faulty change"; else pass "main no longer contains the faulty change"; fi
if grep -q 'Oat Cortado' menu.json; then pass "the good menu change is on main"; else fail "the Oat Cortado change is missing from main"; fi
if "$py" smoke.py "$base/site" >/dev/null; then pass "the deployed site passes the smoke check"; else fail "the deployed site fails the smoke check"; fi

if "$py" "$base/tools/lead_time.py" "$base" >/dev/null 2>&1 && [[ -f $base/times.json ]]; then
  if "$py" - "$base/times.json" <<'PY'
import json, sys
r = json.load(open(sys.argv[1]))
ok = r.get("change_lead_time_minutes", 0) > 0 and r.get("recovery_time_minutes", 0) > 0
print("PASS lead time %s min and recovery time %s min computed from the evidence" % (r.get("change_lead_time_minutes"), r.get("recovery_time_minutes")) if ok
      else "FAIL lead time or recovery time not computable")
sys.exit(0 if ok else 1)
PY
  then :; else fails=$((fails + 1)); fi
else
  fail "lead_time.py could not compute times from the log and history"
fi
if [[ -f $base/blameless_note.md ]]; then
  lines=$(grep -c . "$base/blameless_note.md" || true)
  if (( lines == 5 )); then pass "blameless note has five lines"; else fail "blameless_note.md must have exactly five non-empty lines, found $lines"; fi
else
  fail "blameless_note.md not found"
fi
exit $((fails > 0))
