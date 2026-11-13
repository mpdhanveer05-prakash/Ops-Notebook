#!/usr/bin/env bash
# C10-LAB06 check: PASS/FAIL lines, exits non-zero on any failure. Checks the local repository only.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c10-lab06}"
REPO="$LAB_DIR/brewbase-menu"
rc=0
pass() { echo "PASS $1"; }
fail() { echo "FAIL $1"; rc=1; }

[ -d "$REPO/.git" ] || { echo "FAIL repository not found at $REPO (run setup.sh)"; exit 1; }
cd "$REPO"

if ./run_ci.sh >/dev/null 2>&1; then pass "tests are green on the current checkout"; else fail "tests fail on the current checkout (main is still red)"; fi

branch="$(git rev-parse --abbrev-ref HEAD)"
if [ "$branch" = "main" ]; then pass "you are on main"; else fail "check out main before checking (on $branch)"; fi

if [ -z "$(git status --porcelain)" ]; then pass "working tree is clean (everything committed)"; else fail "uncommitted changes exist"; fi

if git rev-parse -q --verify broken-main >/dev/null; then
  fixes="$(git rev-list --count broken-main..main)"
  if [ "$fixes" -ge 1 ]; then pass "main has $fixes commit(s) after the broken state"; else fail "no commit after the broken state (tag broken-main)"; fi
  if [ -n "$(git rev-list --merges broken-main..main)" ]; then pass "the fix arrived through a merge of a branch (pull-request style)"; else fail "the fix was committed straight to main; use a branch and merge it"; fi
else
  fail "tag broken-main is missing (do not delete it)"
fi

if grep -rqiE "(isinstance\(|assertIsInstance\().*int" tests; then pass "a regression test checks that prices are integers"; else fail "no regression test with isinstance(..., int) found under tests/"; fi

wf=".github/workflows/ci.yml"
if [ -f "$wf" ] && grep -q "pull_request" "$wf" && grep -q "unittest" "$wf"; then pass "workflow still runs the tests on pull requests"; else fail "workflow no longer runs the tests on pull requests"; fi
if grep -qE "ubuntu-20\.04|upload-artifact@v[123]\b|set-output|actions/checkout@v[1-4]\b" "$wf" 2>/dev/null; then fail "workflow uses a retired or deprecated item (DEP-38, DEP-51)"; else pass "workflow uses no retired runner, artifact action or old checkout"; fi

if [ -f PROTECTION.md ] && grep -qi "status checks" PROTECTION.md && grep -qiE "up to date|merge queue" PROTECTION.md; then pass "PROTECTION.md names required status checks and up-to-date branches or a merge queue"; else fail "PROTECTION.md missing or lacks 'status checks' and 'up to date' / 'merge queue'"; fi

if [ -f ANALYSIS.md ]; then
  bad="$(git rev-parse broken-main 2>/dev/null | cut -c1-7)"
  if [ -n "$bad" ] && grep -q "$bad" ANALYSIS.md; then pass "ANALYSIS.md cites the first bad commit ($bad)"; else fail "ANALYSIS.md does not cite the first bad commit id (7+ characters of the commit git bisect reports)"; fi
  if grep -qiE "semantic|combination" ANALYSIS.md; then pass "ANALYSIS.md explains the combination of the two pull requests"; else fail "ANALYSIS.md should explain the failure as a semantic conflict or a combination"; fi
  if grep -qiE "revert|forward" ANALYSIS.md; then pass "ANALYSIS.md says whether you reverted or fixed forward"; else fail "ANALYSIS.md should say revert or forward fix"; fi
else
  fail "ANALYSIS.md not found at the top of the repository"
fi
exit $rc
