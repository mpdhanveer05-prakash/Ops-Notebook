#!/usr/bin/env bash
# C05-LAB07 check: runs ~/c05-lab07/traffic_report.py and compares every report value with its published checksum.
# Usage: bash check.sh            check your traffic_report.py
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab07"
PY="${PYTHON:-python3}"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit "$fails"
fi
script="$work/traffic_report.py"
[[ -f $script ]] || { fail "$script does not exist"; exit 1; }
[[ -f $work/logs/access.log && -f $work/logs/orders-api.jsonl ]] || { fail "logs missing: run setup.sh"; exit 1; }

out=$("$PY" "$here/files/verify_report.py" "$script" "$work/logs/access.log" "$work/logs/orders-api.jsonl" 2>&1 | tr -d '\r') || true
while IFS= read -r line; do
  case $line in
    PASS*) pass "${line#PASS }" ;;
    FAIL*) fail "${line#FAIL }" ;;
    "") ;;
    *) fail "unexpected output: $line" ;;
  esac
done <<< "$out"
grep -q '^PASS messy app log' <<< "$out" || fail "the robustness test did not pass or did not run"

echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))
