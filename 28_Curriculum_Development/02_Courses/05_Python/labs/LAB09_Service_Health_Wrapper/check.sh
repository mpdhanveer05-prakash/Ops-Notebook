#!/usr/bin/env bash
# C05-LAB09 check: runs ~/c05-lab09/svc_health.py against the demo units, stops c05-demo-web to see
# the report and exit code change, and puts a fake `ss` that hangs first on PATH to prove the
# per-command timeout kills it. Prints PASS/FAIL lines; exits non-zero on any failure.
# Usage: bash check.sh            check your work
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
work="$HOME/c05-lab09"
script="$work/svc_health.py"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  for u in c05-demo-web c05-demo-flaky; do
    if [[ -e /etc/systemd/system/$u.service ]]; then fail "$u.service still installed"; else pass "$u.service removed"; fi
  done
  exit $(( fails > 0 ))
fi
[[ -f $script ]] || { fail "$script is missing"; exit 1; }
tmp=$(mktemp -d)
trap 'as_root systemctl start c05-demo-web.service || true; rm -rf "$tmp"' EXIT

# field UNIT_INDEX KEY < json   -> prints the value (Python repr for lists)
field() { python3 -c 'import json,sys; d=json.load(sys.stdin); v=d[int(sys.argv[1])].get(sys.argv[2]); print(json.dumps(v))' "$@"; }

# 1. healthy unit
rc=0; python3 "$script" --json c05-demo-web > "$tmp/ok.json" 2> "$tmp/ok.err" || rc=$?
if (( rc == 0 )); then pass "exit 0 when c05-demo-web is running"; else fail "exit $rc when c05-demo-web is running (expected 0): $(head -n 1 "$tmp/ok.err")"; fi
if python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$tmp/ok.json" 2> /dev/null; then
  pass "--json prints valid JSON"
  [[ $(field 0 active_state < "$tmp/ok.json") == '"active"' ]] && pass "active_state is active" || fail "active_state should be \"active\", got $(field 0 active_state < "$tmp/ok.json")"
  [[ $(field 0 ports < "$tmp/ok.json") == *8091* ]] && pass "ports include 8091" || fail "ports should include 8091, got $(field 0 ports < "$tmp/ok.json")"
  [[ $(field 0 failed_last_hour < "$tmp/ok.json") =~ ^[0-9]+$ ]] && pass "failed_last_hour is a number" || fail "failed_last_hour should be an integer"
else
  fail "--json output is not valid JSON"
fi

# 2. a unit that keeps failing
rc=0; python3 "$script" c05-demo-flaky > /dev/null 2>&1 || rc=$?
if (( rc == 1 )); then pass "exit 1 for the failing unit c05-demo-flaky"; else fail "exit $rc for c05-demo-flaky (expected 1)"; fi

# 3. stop the healthy unit: report and exit code must change
as_root systemctl stop c05-demo-web.service
rc=0; python3 "$script" --json c05-demo-web > "$tmp/stopped.json" 2> /dev/null || rc=$?
if (( rc == 1 )); then pass "exit 1 after stopping c05-demo-web"; else fail "exit $rc after stopping c05-demo-web (expected 1)"; fi
[[ $(field 0 active_state < "$tmp/stopped.json" 2> /dev/null) == '"inactive"' ]] && pass "report shows inactive after stop" || fail "report should show active_state inactive after stop"
as_root systemctl start c05-demo-web.service
sleep 1

# 4. a hanging command is killed after the timeout
mkdir -p "$tmp/bin"
printf '#!/bin/sh\nexec sleep 30\n' > "$tmp/bin/ss"; chmod +x "$tmp/bin/ss"
start=$(date +%s); rc=0
PATH="$tmp/bin:$PATH" python3 "$script" --timeout 2 c05-demo-web > "$tmp/hang.out" 2>&1 || rc=$?
elapsed=$(( $(date +%s) - start ))
if (( elapsed < 10 )); then pass "hanging ss was stopped after ${elapsed}s"; else fail "run took ${elapsed}s with a hanging ss; use timeout="; fi
if (( rc == 3 )); then pass "exit 3 when a command times out"; else fail "exit $rc when a command times out (expected 3)"; fi
grep -qi 'timed out\|timeout\|no answer\|killed' "$tmp/hang.out" && pass "timeout is reported" || fail "output should mention the timeout"

# 5. no shell=True
if grep -v '^[[:space:]]*#' "$script" | grep -q 'shell=True'; then fail "svc_health.py uses shell=True"; else pass "no shell=True"; fi

echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))
