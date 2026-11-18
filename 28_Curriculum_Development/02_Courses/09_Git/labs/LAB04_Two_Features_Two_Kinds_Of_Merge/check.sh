#!/usr/bin/env bash
# C09-LAB04 check.sh — validate the merge lab
set -euo pipefail

WORKDIR="$HOME/c09-work/lab04/brewbase-week"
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

if [[ ! -d "$WORKDIR/.git" ]]; then
  echo "ERROR: repository not found at $WORKDIR — run setup.sh first"
  exit 1
fi
cd "$WORKDIR"

echo "==> Checking merge results"

MERGE_COMMITS=$(git log --oneline --merges | wc -l | tr -d ' ')
check "at least one merge commit exists" "$( [[ "$MERGE_COMMITS" -ge 1 ]] && echo ok || echo "found $MERGE_COMMITS merge commits" )"

CONFLICT_MARKERS=$(grep -c '<<<<<<<' config/app.conf 2>/dev/null || echo "0")
check "no conflict markers in config/app.conf" "$( [[ "$CONFLICT_MARKERS" -eq 0 ]] && echo ok || echo "$CONFLICT_MARKERS marker(s) found" )"

TIMEOUT_VAL=$(grep '^timeout=' config/app.conf | cut -d= -f2 || echo "")
check "config/app.conf has timeout=45 (conflict resolved)" "$( [[ "$TIMEOUT_VAL" == "45" ]] && echo ok || echo "got timeout=$TIMEOUT_VAL, expected 45" )"

check "worker.sh exists" "$( [[ -f worker.sh ]] && echo ok || echo "missing" )"

UNMERGED=$(git branch --no-merged main 2>/dev/null | tr -d ' ' | grep 'feature/' || echo "")
check "no unmerged feature branches remain" "$( [[ -z "$UNMERGED" ]] && echo ok || echo "unmerged: $UNMERGED" )"

COMMITS=$(git log --oneline | wc -l | tr -d ' ')
check "at least 5 commits in history" "$( [[ "$COMMITS" -ge 5 ]] && echo ok || echo "found $COMMITS" )"

echo ""
echo "==> Results: $PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
