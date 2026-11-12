#!/usr/bin/env bash
# C06-LAB12 check: runs ~/c06-lab12/report.sh with awk = mawk and with awk = gawk and compares both
# outputs with a report computed independently in Python. Prints PASS/FAIL lines.
# Usage: bash check.sh            check your work
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
export LC_ALL=C
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab12"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit "$fails"
fi
[[ -f $work/app.log ]] || { fail "$work/app.log missing (run setup.sh first)"; exit 1; }
[[ -s $work/report.sh ]] || { fail "$work/report.sh missing or empty"; exit 1; }
cd "$work"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

python3 "$here/files/reference.py" app.log prices.csv orders.csv > "$tmp/expected"
norm() { sed -e 's/[[:space:]]\{1,\}/ /g' -e 's/^ //' -e 's/ $//' "$1"; }

if grep -v '^[[:space:]]*#' report.sh | grep -qE '(^|[^a-z])(python|perl|ruby|jq|gawk|mawk)([^a-z]|$)'; then
  fail "report.sh should call plain awk (and sort), not python/perl/gawk/mawk directly"
fi

outs=()
for impl in mawk gawk; do
  if ! command -v "$impl" > /dev/null; then fail "$impl is not installed (run setup.sh)"; continue; fi
  mkdir -p "$tmp/$impl"
  ln -sf "$(command -v "$impl")" "$tmp/$impl/awk"
  rc=0
  PATH="$tmp/$impl:$PATH" bash report.sh > "$tmp/out.$impl" 2> "$tmp/err.$impl" || rc=$?
  if (( rc != 0 )); then fail "report.sh exited $rc with $impl: $(head -n 2 "$tmp/err.$impl" | tr '\n' ' ')"; continue; fi
  if diff <(norm "$tmp/out.$impl") <(norm "$tmp/expected") > "$tmp/diff.$impl"; then
    pass "report matches the expected report with awk = $impl"
  else
    fail "report differs with awk = $impl: $(grep '^[<>]' "$tmp/diff.$impl" | head -n 2 | tr '\n' ' ')"
  fi
  outs+=("$tmp/out.$impl")
  if grep -q 'matcha' "$tmp/err.$impl"; then pass "unknown item 'matcha' reported on stderr ($impl)"
  else fail "the order for unknown item 'matcha' should be reported on standard error ($impl)"; fi
done
if (( ${#outs[@]} == 2 )) && cmp -s "${outs[0]}" "${outs[1]}"; then
  pass "mawk and gawk outputs are byte-identical"
elif (( ${#outs[@]} == 2 )); then
  fail "mawk and gawk outputs differ (check sorting of for-in output and printf formats)"
fi

echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))
