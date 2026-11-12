#!/usr/bin/env bash
# C06-LAB20 check: zero ShellCheck findings (at most one justified suppression), shfmt clean, behaviour
# tests pass, and a pre-commit hook that blocks a bad script.
#   bash check.sh            check your work in ~/c06-lab20 (or $C06_LAB20_DIR)
#   bash check.sh --cleaned  confirm cleanup.sh removed the work repository
# Prints PASS/FAIL lines; exits 0 only if everything passes.
# shellcheck disable=SC2015  # "test && pass || fail" is safe: pass and fail always return 0
set -euo pipefail
work=${C06_LAB20_DIR:-$HOME/c06-lab20}
fails=0
pass() { echo "PASS $*"; }
fail() {
  echo "FAIL $*"
  fails=$((fails + 1))
}

if [[ ${1:-} == --cleaned ]]; then
  [[ -e $work ]] && fail "$work still exists" || pass "$work is gone"
  exit $((fails > 0))
fi

s=$work/provision.sh
[[ -f $s ]] || {
  echo "FAIL no $s (run setup.sh)"
  exit 1
}

n=$(shellcheck -f gcc "$s" | wc -l || true)
((n == 0)) && pass "shellcheck reports nothing" || fail "shellcheck still reports $n finding(s)"
sup=$(grep -c '# *shellcheck disable=' "$s" || true)
((sup <= 1)) && pass "$sup suppression(s) (at most 1 allowed)" || fail "$sup suppressions; at most 1 is allowed"
if ((sup == 1)); then
  grep -Eq '# *shellcheck disable=SC[0-9,]+ +#? *[A-Za-z].{10,}' "$s" && pass "the suppression has a justification" \
    || fail "the suppression needs a reason on the same line (# shellcheck disable=SCxxxx  # because ...)"
fi
[[ -z $(shfmt -i 2 -ci -d "$s" 2>&1) ]] && pass "shfmt -i 2 -ci -d reports no differences" || fail "shfmt -d shows differences"
if bash "$work/tests/behaviour-tests.sh" "$s" >/tmp/c06-lab20-bt.$$ 2>&1; then
  pass "behaviour tests pass ($(grep -c '^PASS' /tmp/c06-lab20-bt.$$) cases)"
else
  fail "behaviour tests fail: $(grep '^FAIL' /tmp/c06-lab20-bt.$$ | head -n 3 | tr '\n' ' ')"
fi
rm -f /tmp/c06-lab20-bt.$$

hook=$work/.git/hooks/pre-commit
if [[ -x $hook ]]; then
  pass "pre-commit hook installed and executable"
  bad=$work/zz-check-bad.sh
  # shellcheck disable=SC2016  # the bad script is written literally
  printf '#!/bin/bash\nfor f in `ls *.txt`; do echo $f; done\n' >"$bad"
  git -C "$work" add zz-check-bad.sh
  before=$(git -C "$work" rev-parse HEAD)
  if git -C "$work" commit -q -m "check.sh: this commit must be refused" >/dev/null 2>&1; then
    fail "the hook let a script with ShellCheck findings be committed"
    git -C "$work" reset -q --soft "$before"
  else
    pass "the hook blocked a commit of a bad script"
  fi
  git -C "$work" rm -q --cached zz-check-bad.sh >/dev/null 2>&1 || true
  rm -f "$bad"
else
  fail "no executable $hook"
fi

exit $((fails > 0))
