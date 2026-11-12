#!/usr/bin/env bash
# C06-LAB10 check: runs each function in ~/c06-lab10/answers.sh with a 5-second limit and compares its
# output with answers computed independently in Python. Prints PASS/FAIL lines; exits non-zero on failure.
# Usage: bash check.sh            check your work
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
export LC_ALL=C
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab10"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit "$fails"
fi
[[ -f $work/access.log ]] || { fail "$work/access.log missing (run setup.sh first)"; exit 1; }
[[ -f $work/answers.sh ]] || { fail "$work/answers.sh missing"; exit 1; }
cd "$work"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
python3 "$here/files/reference.py" access.log "$tmp"

norm() { sed -e 's/[[:space:]]\{1,\}/ /g' -e 's/^ //' -e 's/ $//' "$1"; }

for n in 01 02 03 04 05 06 07 08 09 10; do
  q="q$n"
  if ! bash -c ". ./answers.sh; declare -F $q" > /dev/null 2>&1; then
    fail "$q: function not defined in answers.sh"
    continue
  fi
  start=$(date +%s%N)
  rc=0
  timeout 5 bash -c ". ./answers.sh; LOG=access.log; $q" > "$tmp/$q.out" 2> "$tmp/$q.err" || rc=$?
  ms=$(( ($(date +%s%N) - start) / 1000000 ))
  if (( rc == 124 )); then fail "$q: took longer than 5 seconds"; continue; fi
  if diff <(norm "$tmp/$q.out") <(norm "$tmp/$q.txt") > "$tmp/$q.diff"; then
    pass "$q: correct (${ms} ms)"
  else
    fail "$q: output differs from the expected answer (first lines: $(head -n 4 "$tmp/$q.diff" | tr '\n' ' '))"
  fi
done

echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))
