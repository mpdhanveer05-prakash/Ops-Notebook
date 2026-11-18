#!/usr/bin/env bash
# C09-LAB11 check: is the bad day repaired, with nothing lost?
#   bash check.sh            check the repaired clone and shared repository
#   bash check.sh --cleaned  check that cleanup.sh removed the work directory
# Prints PASS/FAIL lines and exits 1 if anything fails.
set -euo pipefail
WORK="${C09_LAB11_DIR:-$HOME/c09-lab11}"
TOKEN="bbtok_FAKE_4f9a2c7e81d05b36"
CLONE="$WORK/brewbase-ops"
SHARED="$WORK/shared.git"
export GIT_CONFIG_NOSYSTEM=1

if [[ "${1:-}" == --cleaned ]]; then
  if [[ -e "$WORK" ]]; then echo "FAIL $WORK still exists"; exit 1; fi
  echo "PASS $WORK removed"; exit 0
fi
[[ -e "$WORK/.c09-lab11" && -d "$SHARED" ]] || { echo "FAIL $WORK not found: run setup.sh first"; exit 1; }
[[ -d "$CLONE/.git" ]] || { echo "FAIL $CLONE is not a Git working tree (re-clone shared.git into it)"; exit 1; }

fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
c() { git -C "$CLONE" "$@"; }
s() { git -C "$SHARED" "$@"; }

# 1. The two days of lost commits are back on main (subjects, because a history rewrite changes their IDs)
lost=("feat(healthcheck): report data disk usage"
      "feat(healthcheck): exit 2 when the data disk is above 90%"
      "docs(runbook): add disk alert section"
      "feat(backup): keep backups for 14 days"
      "test(healthcheck): add a syntax smoke test"
      "docs(changelog): prepare notes for 1.1.0")
subjects=$(c log main --format=%s 2>/dev/null || true)
missing=0
for m in "${lost[@]}"; do grep -qxF -- "$m" <<<"$subjects" || missing=$((missing + 1)); done
if ((missing == 0)); then pass "main contains all 6 commits from 9-10 November"; else fail "main is missing $missing of the 6 commits lost by the hard reset (look in git reflog)"; fi

# 2. The deleted branch exists again, locally and on the shared repository, with its three commits
branch_ok() { # branch_ok <git fn> <ref>
  local log
  log=$("$1" log --format=%s "$2" 2>/dev/null) || return 1
  grep -qxF "feat(loyalty): add points table" <<<"$log" &&
    grep -qxF "feat(loyalty): award points per 100 rupees" <<<"$log" &&
    grep -qxF "docs(loyalty): explain points" <<<"$log"
}
if branch_ok c refs/heads/feature/loyalty-points || branch_ok c refs/remotes/origin/feature/loyalty-points; then
  pass "feature/loyalty-points is back in your clone with its 3 commits"
else
  fail "feature/loyalty-points is missing (or incomplete) in your clone"
fi
if branch_ok s refs/heads/feature/loyalty-points; then pass "feature/loyalty-points is on the shared repository"; else fail "feature/loyalty-points has not been pushed to shared.git"; fi

# 3. The bisect result names the commit that introduced the regression
bad=$(s log main --format='%H %s' 2>/dev/null | awk '$2 == "refactor(price):" && $3 == "simplify" {print $1}' | head -n 1)
answer=$(grep -oE '\b[0-9a-f]{7,40}\b' "$WORK/bisect-result.txt" 2>/dev/null | head -n 1 || true)
if [[ -n $bad && -n $answer && $bad == "$answer"* ]]; then
  pass "bisect-result.txt names the first bad commit (${bad:0:12})"
else
  fail "bisect-result.txt (next to the clone) must contain the ID of the first bad commit found with git bisect"
fi

# 4. The regression was undone with git revert (history kept), and the test passes on main
messages=$(c log main --format=%B 2>/dev/null || true)
if [[ -n $bad ]] && grep -qF "This reverts commit $bad" <<<"$messages"; then
  pass "main has a revert of ${bad:0:12}"
else
  fail "no 'git revert' of the first bad commit on main"
fi
tmp=$(mktemp -d)
if c archive main | tar -x -C "$tmp" 2>/dev/null && (cd "$tmp" && bash "$WORK/tools/test-price.sh" >/dev/null); then
  pass "tools/test-price.sh passes on main"
else
  fail "tools/test-price.sh fails on main"
fi
rm -rf "$tmp"

# 5. Nothing else was lost: 50 original commits plus at least the revert
n=$(c rev-list --count main 2>/dev/null || echo 0)
if ((n >= 51)); then pass "main has $n commits (50 original + your fixes)"; else fail "main has only $n commits; expected at least 51"; fi

# 6. The shared repository has the repaired main
if [[ $(s rev-parse main 2>/dev/null) == $(c rev-parse main 2>/dev/null) ]]; then
  pass "shared.git main matches your main"
else
  fail "shared.git main differs from your main: push it (a rewrite needs --force-with-lease or --force)"
fi

# 7. No reachable object anywhere contains the token
leaks() { "$1" rev-list --objects --all | cut -d' ' -f1 | "$1" cat-file --batch 2>/dev/null | grep -caF "$TOKEN" || true; }
lc=$(leaks c); ls_=$(leaks s)
if [[ $lc == 0 ]]; then pass "no reachable object in your clone contains the token"; else fail "$lc reachable object(s) in your clone still contain the token"; fi
if [[ $ls_ == 0 ]]; then pass "no reachable object in shared.git contains the token"; else fail "$ls_ reachable object(s) in shared.git still contain the token"; fi
if [[ $(s tag -l v1.0.0) == v1.0.0 ]]; then pass "tag v1.0.0 still exists on shared.git"; else fail "tag v1.0.0 is missing from shared.git"; fi

# 8. Leftover debugging files cleaned; nothing uncommitted
if [[ -z $(c status --porcelain) ]]; then pass "working tree is clean (no untracked leftovers)"; else fail "working tree not clean: git status --short, then git clean -n before -fd"; fi

# 9. The incident note records rotation
note="$WORK/incident-note.md"
if [[ -f $note ]] && grep -qiE 'rotat' "$note" && grep -qiE 'token' "$note"; then
  pass "incident-note.md records that the token must be rotated"
else
  fail "incident-note.md missing, or it does not say the token must be rotated"
fi

if ((fails > 0)); then echo "RESULT: $fails check(s) failed"; exit 1; fi
echo "RESULT: all checks passed"
