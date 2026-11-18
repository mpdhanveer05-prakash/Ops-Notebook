#!/usr/bin/env bash
# C09-LAB03 check.sh — validate all three lab parts
set -euo pipefail

PASS=0
FAIL=0

check() {
  local desc="$1"
  local result="$2"
  if [[ "$result" == "ok" ]]; then
    echo "  PASS: $desc"
    ((PASS++)) || true
  else
    echo "  FAIL: $desc — $result"
    ((FAIL++)) || true
  fi
}

echo "==> Checking Part A: plumbing repository"
PLUMB="$HOME/c09-work/lab03/plumbing"
if [[ -d "$PLUMB/.git" ]]; then
  cd "$PLUMB"
  COUNT=$(git log --oneline 2>/dev/null | wc -l | tr -d ' ')
  check "plumbing repo has 2 commits" "$( [[ "$COUNT" == "2" ]] && echo ok || echo "found $COUNT commits" )"
  MAIN_SHA=$(cat .git/refs/heads/main 2>/dev/null || echo "")
  check "refs/heads/main exists and is non-empty" "$( [[ -n "$MAIN_SHA" ]] && echo ok || echo "missing or empty" )"
  PARENT_COUNT=$(git log --format="%P" | grep -c '.' || true)
  check "second commit has a parent" "$( [[ "$PARENT_COUNT" -ge 1 ]] && echo ok || echo "no parents found" )"
else
  check "plumbing repo exists" "directory $PLUMB not found"
fi

echo ""
echo "==> Checking Part B: answers.txt"
ANSWERS="$HOME/c09-work/lab03/answers.txt"
if [[ -f "$ANSWERS" ]]; then
  check "answers.txt exists" "ok"
  for q in Q1 Q2 Q3 Q4 Q5; do
    VAL=$(grep "^${q}=" "$ANSWERS" | cut -d= -f2 || echo "")
    check "$q is set in answers.txt" "$( [[ -n "$VAL" ]] && echo ok || echo "missing" )"
  done
  Q2_VAL=$(grep "^Q2=" "$ANSWERS" | cut -d= -f2 || echo "")
  check "Q2 equals 3 (three unique README blobs)" "$( [[ "$Q2_VAL" == "3" ]] && echo ok || echo "got $Q2_VAL, expected 3" )"
  Q4_VAL=$(grep "^Q4=" "$ANSWERS" | cut -d= -f2 || echo "")
  check "Q4 equals 3 (three root tree entries)" "$( [[ "$Q4_VAL" == "3" ]] && echo ok || echo "got $Q4_VAL, expected 3" )"
  FIVE="$HOME/c09-work/lab03/five-commits"
  if [[ -d "$FIVE/.git" ]]; then
    cd "$FIVE"
    EXP_Q1=$(git ls-tree "$(git cat-file -p "$(git rev-parse HEAD~2)" | grep '^tree' | awk '{print $2}')" README.md | awk '{print $3}')
    GOT_Q1=$(grep "^Q1=" "$ANSWERS" | cut -d= -f2 || echo "")
    check "Q1 matches actual blob SHA for README.md at HEAD~2" "$( [[ "$GOT_Q1" == "$EXP_Q1" ]] && echo ok || echo "got $GOT_Q1, expected $EXP_Q1" )"
    EXP_Q3=$(git rev-parse HEAD^{tree})
    GOT_Q3=$(grep "^Q3=" "$ANSWERS" | cut -d= -f2 || echo "")
    check "Q3 matches actual tree SHA at HEAD" "$( [[ "$GOT_Q3" == "$EXP_Q3" ]] && echo ok || echo "got $GOT_Q3, expected $EXP_Q3" )"
  fi
else
  check "answers.txt exists" "file not found at $ANSWERS"
fi

echo ""
echo "==> Checking Part C: recovery branch"
FIVE="$HOME/c09-work/lab03/five-commits"
if [[ -d "$FIVE/.git" ]]; then
  cd "$FIVE"
  BRANCHES=$(git branch | tr -d ' *')
  check "recovery branch exists in five-commits repo" "$( echo "$BRANCHES" | grep -q '^recovery$' && echo ok || echo "branch 'recovery' not found" )"
  if git branch | grep -q recovery; then
    REC_COUNT=$(git log --oneline recovery | wc -l | tr -d ' ')
    check "recovery branch has 6 commits (5 original + 1 detached)" "$( [[ "$REC_COUNT" == "6" ]] && echo ok || echo "found $REC_COUNT, expected 6" )"
  fi
else
  check "five-commits repo exists for Part C check" "not found"
fi

echo ""
echo "==> Results: $PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
