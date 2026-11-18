#!/usr/bin/env bash
# C09-LAB02 check: is brewbase-ops versioned with the right ignore rules, split into the right commits,
# with Conventional Commits messages, and are the five history answers correct?
#   bash check.sh            check the repository
#   bash check.sh --cleaned  check that cleanup.sh removed the lab folder
set -euo pipefail
WORK="${C09_WORK:-$HOME/c09-work}"
DIR="$WORK/lab02"
REPO="$DIR/brewbase-ops"
ANS="$DIR/answers.txt"

if [[ "${1:-}" == --cleaned ]]; then
  if [[ -e "$DIR" ]]; then echo "FAIL $DIR still exists"; exit 1; fi
  echo "PASS $DIR removed"; exit 0
fi
[[ -e "$DIR/.c09-lab02" ]] || { echo "FAIL $DIR not found: run setup.sh first"; exit 1; }
if ! git -C "$REPO" rev-parse --verify -q HEAD >/dev/null 2>&1; then
  echo "FAIL $REPO is not a repository with commits yet (README steps 2-3)"; echo "RESULT: 1 check(s) failed"; exit 1
fi
cd "$REPO"

fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
CC='^(feat|fix|docs|chore|refactor|test|ci|build|perf|style)(\([a-z0-9._/-]+\))?!?: [^ ].*$'

# 1. Ignore rules: these must be ignored, .env.example must not be
for p in .env logs/orders.log logs/archive/orders-2026-11-01.log bin/.check-orders.swp tmp/report-cache.json; do
  if git check-ignore -q -- "$p"; then pass "$p is ignored"; else fail "$p is not ignored (git check-ignore -v $p)"; fi
done
if git check-ignore -q -- .env.example; then fail ".env.example is ignored, but it must be shared (placeholders only)"; else pass ".env.example is not ignored"; fi
if git ls-files --error-unmatch .gitignore .env.example >/dev/null 2>&1; then pass ".gitignore and .env.example are committed"; else fail ".gitignore and .env.example must both be tracked"; fi

# 2. Nothing secret or generated was EVER committed (any commit, any branch)
ever=$(git log --all --format= --name-only | sort -u)
bad=$(grep -E '(^|/)\.env$|^logs/|\.log$|\.swp$|^tmp/' <<< "$ever" || true)
if [[ -z $bad ]]; then pass "no .env, log, swap or tmp file appears in any commit"; else fail "these paths were committed at some point: $(tr '\n' ' ' <<< "$bad")"; fi

# 3. Branch, commit count and shape: one import commit, then exactly three commits
br=$(git branch --show-current)
if [[ $br == main ]]; then pass "the branch is main"; else fail "the branch is '$br', expected main (git branch -m main; set init.defaultBranch, C09-L01)"; fi
mapfile -t commits < <(git rev-list --reverse HEAD)
if (( ${#commits[@]} == 4 )); then pass "main has 4 commits (import + 3)"; else fail "main has ${#commits[@]} commits, expected 4: the import commit and exactly three more"; fi
root=${commits[0]}
for f in bin/check-orders bin/bb-logs config/app.conf lib/common.sh README.md; do
  if git cat-file -e "$root:$f" 2>/dev/null; then :; else fail "the import commit does not contain $f"; fi
done
for f in bin/check-orders bin/bb-logs; do
  mode=$(git ls-tree HEAD -- "$f" | cut -d' ' -f1)
  if [[ $mode == 100755 ]]; then pass "$f is committed as executable"; else fail "$f has mode '$mode', expected 100755"; fi
done

# 4. The split: classify each later commit by the files it changed and the lines it added
seen_fix=0 seen_feat=0 seen_docs=0
for c in "${commits[@]:1}"; do
  files=$(git diff-tree --no-commit-id --name-only -r "$c" | sort | tr '\n' ' ')
  subj=$(git log -1 --format=%s "$c")
  added=$(git show --format= "$c" | grep '^+' || true)
  short=$(git rev-parse --short "$c")
  if [[ $files == "bin/check-orders " ]] && grep -q 'curl -fsS' <<< "$added" && ! grep -q 'BB_TIMEOUT  seconds' <<< "$added"; then
    seen_fix=1
    if [[ $subj == fix* ]]; then pass "$short is the bug fix alone, typed fix: $subj"; else fail "$short holds the bug fix but its type is not fix: $subj"; fi
  elif [[ $files == "bin/bb-logs " ]]; then
    seen_feat=1
    if [[ $subj == feat* ]]; then pass "$short is the --since feature alone, typed feat: $subj"; else fail "$short holds the new option but its type is not feat: $subj"; fi
  elif [[ $files == "README.md bin/check-orders " ]] && grep -q 'BB_TIMEOUT  seconds' <<< "$added" && ! grep -q 'curl -fsS' <<< "$added"; then
    seen_docs=1
    if [[ $subj == docs* ]]; then pass "$short is the documentation (README + usage comment), typed docs: $subj"; else fail "$short holds the documentation but its type is not docs: $subj"; fi
  else
    fail "$short mixes or misplaces changes (files: $files): use git add -p to separate the fix from the comment"
  fi
done
(( seen_fix )) || fail "no commit contains only the curl -f bug fix in bin/check-orders"
(( seen_feat )) || fail "no commit contains only the bb-logs --since feature"
(( seen_docs )) || fail "no commit contains only the README section and the BB_TIMEOUT usage comment"

# 5. Every message follows Conventional Commits, summary <= 72 characters
msgs_ok=1
while IFS= read -r line; do
  if [[ ! $line =~ $CC ]] || (( ${#line} > 72 )); then msgs_ok=0; fail "message does not follow 'type(scope): summary' (max 72): $line"; fi
done < <(git log --format=%s)
(( msgs_ok )) && pass "all summaries follow Conventional Commits and are at most 72 characters"

# 6. Working tree clean (ignored files may remain)
dirty=$(git status --porcelain)
if [[ -z $dirty ]]; then pass "working tree is clean"; else fail "uncommitted changes: $(tr '\n' ' ' <<< "$dirty")"; fi

# 7. The five history questions
if [[ ! -f $ANS ]]; then
  fail "answers file $ANS not found (README step 5)"
else
  ans() { sed -n "s/^$1=[[:space:]]*//p" "$ANS" | head -n 1 | tr -d '\r' | sed 's/[[:space:]]*$//'; }
  since_commit=$(git log --format=%H -S'--since' | tail -n 1)
  a=$(ans Q1)
  if [[ ${#a} -ge 7 && $since_commit == "$a"* ]]; then pass "Q1 commit that added --since: $a"; else fail "Q1 '$a' is not the commit that added --since (hint: git log -S)"; fi
  n_root=$(git show --format= --name-only "$root" | grep -c .)
  if [[ $(ans Q2) == "$n_root" ]]; then pass "Q2 files in the import commit: $n_root"; else fail "Q2 '$(ans Q2)' is not the number of files in the import commit"; fi
  if [[ $(ans Q3) == bin/check-orders ]]; then pass "Q3 file changed by the fix: bin/check-orders"; else fail "Q3 '$(ans Q3)' is not the file the fix commit changed"; fi
  n_co=$(git log --format=%h -- bin/check-orders | grep -c .)
  if [[ $(ans Q4) == "$n_co" ]]; then pass "Q4 commits that changed bin/check-orders: $n_co"; else fail "Q4 '$(ans Q4)' is not the number of commits that changed bin/check-orders"; fi
  d_root=$(git log -1 --format=%ad --date=short "$root")
  if [[ $(ans Q5) == "$d_root" ]]; then pass "Q5 date of the import commit: $d_root"; else fail "Q5 '$(ans Q5)' is not the import commit's author date (YYYY-MM-DD)"; fi
fi

if (( fails > 0 )); then echo "RESULT: $fails check(s) failed"; exit 1; fi
echo "RESULT: all checks passed"
