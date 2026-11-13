#!/usr/bin/env bash
# C05-LAB13 check: runs ~/c05-lab13/inventory_report.py against a fresh mock for each of five seeds (separate
# port 8131) and compares the count with the mock's ground truth, with no retry-storm violations.
# Must FAIL right after setup.sh and PASS after a correct fix.
# Usage: bash check.sh            check your fix
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab13"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit $(( fails > 0 ))
fi
vpy="$work/.venv/bin/python"; [[ -x $vpy ]] || vpy="$work/.venv/Scripts/python"
[[ -x $vpy && -f $work/inventory_report.py ]] || { fail "run setup.sh first"; exit 1; }
out=$("$vpy" "$here/files/check_runs.py" "$work/mock_inventory_api.py" "$work/inventory_report.py" 8131 2>&1 | tr -d '\r') || true
while IFS= read -r line; do
  case $line in
    PASS*) pass "${line#PASS }" ;;
    FAIL*) fail "${line#FAIL }" ;;
    "") ;;
    *) fail "checker: $line" ;;
  esac
done <<< "$out"
code=$(grep -v '^[[:space:]]*#' "$work/inventory_report.py")
if grep -q 'timeout' <<< "$code"; then pass "requests have a timeout"; else fail "no timeout in the report script"; fi
if grep -q 'sleep' <<< "$code"; then pass "the script waits between retries"; else fail "no sleep: retries cannot back off"; fi
echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))
