#!/usr/bin/env bash
# C05-LAB06 check: runs ~/c05-lab06/archive_logs.py against a fresh sandbox of logs (files/verify_archive.py).
# Usage: bash check.sh            check your archive_logs.py
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab06"
PY="${PYTHON:-python3}"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit "$fails"
fi
script="$work/archive_logs.py"
[[ -f $script ]] || { fail "$script does not exist"; exit 1; }

out=$("$PY" "$here/files/verify_archive.py" "$script" "$here/files/make_logs.py" 2>&1 | tr -d '\r') || true
while IFS= read -r line; do
  case $line in
    PASS*) pass "${line#PASS }" ;;
    FAIL*) fail "${line#FAIL }" ;;
    "") ;;
    *) fail "unexpected output: $line" ;;
  esac
done <<< "$out"
grep -q '^PASS second run changes nothing' <<< "$out" || fail "the scenario did not complete"

echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))
