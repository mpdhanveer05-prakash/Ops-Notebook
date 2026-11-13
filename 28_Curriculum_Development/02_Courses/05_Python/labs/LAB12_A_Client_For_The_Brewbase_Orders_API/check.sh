#!/usr/bin/env bash
# C05-LAB12 check: starts a fresh mock orders-api on 127.0.0.1:8071 and runs the provided acceptance
# tests against ~/c05-lab12/brewbase_client.py, then stops the mock. Also checks that the client sets
# a timeout and never disables TLS verification.
# Usage: bash check.sh            check your work
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab12"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  if bash "$here/files/serve-mock.sh" status 8070 > /dev/null 2>&1; then fail "mock still running on 8070"; else pass "no mock running on 8070"; fi
  exit $(( fails > 0 ))
fi
py="$work/.venv/bin/python"; [[ -x $py ]] || py="$work/.venv/Scripts/python"
[[ -x $py && -f $work/brewbase_client.py ]] || { fail "run setup.sh first"; exit 1; }
trap 'bash "$here/files/serve-mock.sh" stop 8071 > /dev/null 2>&1 || true' EXIT
bash "$here/files/serve-mock.sh" stop 8071 > /dev/null 2>&1 || true
bash "$here/files/serve-mock.sh" start 8071 > /dev/null
if BREWBASE_TOKEN=lab-token-123 "$py" "$here/files/acceptance.py" http://127.0.0.1:8071 "$work"; then :; else fails=$((fails + 1)); fi
code=$(grep -v '^[[:space:]]*#' "$work/brewbase_client.py")
if grep -q 'verify *= *False' <<< "$code"; then fail "verify=False found - never disable TLS verification"; else pass "TLS verification is not disabled"; fi
if grep -q 'timeout' <<< "$code"; then pass "the client sets timeouts"; else fail "no timeout found in the client"; fi
if grep -q 'lab-token-123' <<< "$code"; then fail "the token is hard-coded in the client"; else pass "no hard-coded token"; fi
echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))
