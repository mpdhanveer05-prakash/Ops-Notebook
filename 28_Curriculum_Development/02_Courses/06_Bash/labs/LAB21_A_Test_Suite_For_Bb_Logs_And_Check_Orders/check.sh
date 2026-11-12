#!/usr/bin/env bash
# C06-LAB21 check: at least 20 bats tests, all passing, and at least 4 of 5 planted bugs caught.
#   bash check.sh            check ~/c06-lab21 (or $C06_LAB21_DIR)
#   bash check.sh --cleaned  confirm cleanup.sh removed the work directory
# Prints PASS/FAIL lines; exits 0 only if everything passes.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
work=${C06_LAB21_DIR:-$HOME/c06-lab21}
fails=0
pass() { echo "PASS $*"; }
fail() {
  echo "FAIL $*"
  fails=$((fails + 1))
}

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work is gone"; fi
  exit $((fails > 0))
fi

bats=$work/tests/test_helper/bats-core/bin/bats
[[ -x $bats ]] || {
  echo "FAIL no pinned bats in $work/tests/test_helper (run setup.sh)"
  exit 1
}
shopt -s nullglob
files=("$work"/tests/*.bats)
if ((${#files[@]} == 0)); then
  echo "FAIL no tests/*.bats files yet"
  exit 1
fi
n=$("$bats" --count "${files[@]}")
if ((n >= 20)); then pass "$n tests (at least 20)"; else fail "only $n tests, need at least 20"; fi
for f in bin/bb-logs bin/check-orders; do
  if grep -qs "$f" "${files[@]}"; then pass "tests exercise $f"; else fail "no test mentions $f"; fi
done
if grep -qs 'STUBS\|stub' "${files[@]}" "$work"/tests/*.bash; then pass "tests use stubs"; else fail "no stubs found (curl and systemctl must be stubbed)"; fi

if "$bats" "$work/tests" >/tmp/c06-lab21-bats.$$ 2>&1; then
  pass "all tests pass"
else
  fail "failing tests: $(grep -c '^not ok\|✗' /tmp/c06-lab21-bats.$$ || true) (run bats yourself to see them)"
fi
rm -f /tmp/c06-lab21-bats.$$

echo "INFO mutation test (runs your suite five times)..."
if out=$(BATS=$bats bash "$here/files/mutate.sh" "$work" 2>&1); then
  pass "$(tail -n 1 <<<"$out")"
else
  fail "$(tail -n 1 <<<"$out"); need at least 4 of 5"
fi
grep -E '^(CAUGHT|SURVIVED|ERROR)' <<<"$out" | sed 's/^/INFO   /' || true

exit $((fails > 0))
