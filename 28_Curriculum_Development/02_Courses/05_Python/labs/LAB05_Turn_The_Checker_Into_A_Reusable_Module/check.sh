#!/usr/bin/env bash
# C05-LAB05 check: imports checks.py, tests its functions and runs both thin scripts.
# Usage: bash check.sh            check ~/c05-lab05
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab05"
PY="${PYTHON:-python3}"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit "$fails"
fi
for f in checks.py check_host.py check_ports.py; do
  [[ -f $work/$f ]] || fail "$work/$f does not exist"
done
if (( fails > 0 )); then echo "---"; echo "$fails check(s) failed."; exit 1; fi
cd "$work"

# 1. Importing the module (and the scripts) prints nothing and does not exit.
for m in checks check_host check_ports; do
  out=$("$PY" -c "import $m; print('imported')" 2>&1 | tr -d '\r') || true
  if [[ $out == imported ]]; then pass "import $m has no side effects"
  else fail "import $m printed or failed: $out"; fi
done

# 2. The module's functions behave as specified (plain asserts in files/test_checks.py).
out=$("$PY" "$here/files/test_checks.py" "$work" 2>&1 | tr -d '\r') || true
if [[ $out == "functions ok" ]]; then pass "classify, check_disk, check_tcp and summarise behave as specified"
else fail "module tests: $out"; fi

# 3. The thin scripts use the module and can be imported safely.
for f in check_host.py check_ports.py; do
  if grep -Eq '^(import checks|from checks import)' "$f"; then pass "$f imports checks"; else fail "$f does not import checks"; fi
  if grep -q "__name__ == .__main__." "$f"; then pass "$f has a __main__ guard"; else fail "$f has no __main__ guard"; fi
done
rc=0; out=$("$PY" check_host.py / 2>&1 | tr -d '\r') || rc=$?
if [[ $out =~ ^(OK|WARNING|CRITICAL)\ -\  ]]; then pass "check_host.py runs: $out"
else fail "check_host.py: $out"; fi

# 4. check_ports.py against a listening and a closed local port (files/port_fixture.py).
rc=0; out=$("$PY" "$here/files/port_fixture.py" "$work/check_ports.py" 2>&1 | tr -d '\r') || rc=$?
while IFS= read -r line; do
  case $line in
    PASS*) pass "${line#PASS }" ;;
    FAIL*) fail "${line#FAIL }" ;;
    *) [[ -n $line ]] && echo "  $line" ;;
  esac
done <<< "$out"

echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))
