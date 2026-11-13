#!/usr/bin/env bash
# C05-LAB08 check: runs ~/c05-lab08/verify_backups.py against healthy backups and three injected faults,
# and checks the incident note.  Must FAIL right after setup.sh and PASS after a correct fix.
# Usage: bash check.sh            check your fix
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab08"
PY="${PYTHON:-python3}"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit "$fails"
fi
script="$work/verify_backups.py"
[[ -f $script ]] || { fail "$script does not exist (run setup.sh)"; exit 1; }

out=$("$PY" "$here/files/fault_harness.py" "$script" "$here/files/make_backups.py" 2>&1 | tr -d '\r') || true
while IFS= read -r line; do
  case $line in
    PASS*) pass "${line#PASS }" ;;
    FAIL*) fail "${line#FAIL }" ;;
    "") ;;
    *) fail "harness: $line" ;;
  esac
done <<< "$out"

if grep -Eq '^[[:space:]]*except[[:space:]]*:' "$script"; then fail "a bare 'except:' is still in the script"
else pass "no bare except"; fi
note="$work/INCIDENT.md"
if [[ -f $note ]] && (( $(grep -c '[^[:space:]]' "$note") >= 5 )); then pass "INCIDENT.md has at least five lines"
else fail "write a five-line incident note in $note"; fi

echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))
