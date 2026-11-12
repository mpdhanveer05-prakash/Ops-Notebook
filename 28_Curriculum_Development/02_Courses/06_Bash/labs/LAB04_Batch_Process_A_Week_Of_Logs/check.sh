#!/usr/bin/env bash
# C06-LAB04 check: run ~/c06-lab04/count-errors.sh (or LAB04_SCRIPT=path) on freshly generated logs
# and compare its output byte for byte with files/expected-report.txt.
#   bash check.sh            the comparison plus ShellCheck and two structural checks
#   bash check.sh --cleaned  confirm cleanup.sh removed ~/c06-lab04
# shellcheck disable=SC2015  # pass and fail always return 0
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script=${LAB04_SCRIPT:-$HOME/c06-lab04/count-errors.sh}
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  [[ -e $HOME/c06-lab04 ]] && fail "$HOME/c06-lab04 still exists" || pass "$HOME/c06-lab04 removed"
  exit $((fails > 0))
fi
[[ -f $script ]] || { echo "FAIL $script not found (run setup.sh, then write it)"; exit 1; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
bash "$here/files/gen-logs.sh" "$tmp/logs"

bash "$script" "$tmp/logs" >"$tmp/out" 2>"$tmp/err" && rc=0 || rc=$?
[[ $rc -eq 0 ]] && pass "exit status 0" || fail "exit status $rc ($(head -n 2 "$tmp/err"))"
if diff "$tmp/out" "$here/files/expected-report.txt" >"$tmp/diff"; then
  pass "report matches the expected report exactly"
else
  fail "report differs (< yours, > expected):"; sed 's/^/     /' "$tmp/diff"
  grep -q 'brewbase-2026-11-05.log' "$tmp/diff" && echo "     hint: 2026-11-05 has no trailing newline - is its last line counted?"
  grep -q 'TOTAL' "$tmp/diff" && echo "     hint: is the total kept in a variable that survives the loop (no pipe into while)?"
fi

# The same run from another directory, with a path containing a space
mkdir -p "$tmp/with space"
mv "$tmp/logs" "$tmp/with space/logs"
(cd / && bash "$script" "$tmp/with space/logs") >"$tmp/out2" 2>/dev/null || true
cmp -s "$tmp/out2" "$here/files/expected-report.txt" && pass "works for a directory path with a space" \
  || fail "output differs when the directory path contains a space (quote \"\$dir\")"

bash "$script" >/dev/null 2>&1 && rc=0 || rc=$?
[[ $rc -ne 0 ]] && pass "no argument: non-zero exit ($rc)" || fail "no argument: exit 0 (expected a usage error)"
grep -Eq '(^|[^[:alnum:]_])ls([[:space:]]|$)' "$script" && fail "parses ls output; loop over a glob instead" || pass "does not parse ls"
if command -v shellcheck >/dev/null; then
  shellcheck "$script" >/dev/null 2>&1 && pass "shellcheck: no findings" || fail "shellcheck: findings; run shellcheck $script"
else fail "shellcheck: not installed (sudo apt-get install -y shellcheck)"; fi

if ((fails == 0)); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
