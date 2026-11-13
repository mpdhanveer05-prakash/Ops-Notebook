#!/usr/bin/env bash
# C05-LAB14 check: starts a fresh chat sink (8143) and your receiver (8144), sends signed, tampered, unsigned
# and repeated deliveries, and checks status codes and the number of chat messages. Also scans receiver.py.
# Usage: bash check.sh            check your work
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab14"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit $(( fails > 0 ))
fi
vpy="$work/.venv/bin/python"; [[ -x $vpy ]] || vpy="$work/.venv/Scripts/python"
[[ -x $vpy && -f $work/receiver.py ]] || { fail "run setup.sh first"; exit 1; }
out=$("$vpy" "$here/files/acceptance.py" "$work/receiver.py" 2>&1 | tr -d '\r') || true
while IFS= read -r line; do
  case $line in
    PASS*) pass "${line#PASS }" ;;
    FAIL*) fail "${line#FAIL }" ;;
    "" | ---* | "All acceptance"*) ;;
    *) echo "     $line" ;;
  esac
done <<< "$out"
code=$(grep -v '^[[:space:]]*#' "$work/receiver.py")
if grep -q 'compare_digest' <<< "$code"; then pass "uses hmac.compare_digest"; else fail "compare signatures with hmac.compare_digest, not =="; fi
if grep -Eq 'get_data|request\.data' <<< "$code"; then pass "reads the raw request body"; else fail "verify the signature over the raw bytes (request.get_data())"; fi
if grep -Eq "SECRET *= *b?[\"'][^\"']" <<< "$code"; then fail "the secret is hard-coded in receiver.py"; else pass "no hard-coded secret"; fi
echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))
