#!/usr/bin/env bash
# C09-LAB11 reference solution: the commands a learner would type, in a safe order, as a script.
# Order matters: recover first (the reflog is the evidence), then fix forward (bisect + revert),
# and rewrite history LAST, because git filter-repo expires reflogs and prunes unreachable objects.
set -euo pipefail
WORK="${C09_LAB11_DIR:-$HOME/c09-lab11}"
TOKEN="bbtok_FAKE_4f9a2c7e81d05b36"
export GIT_CONFIG_NOSYSTEM=1
git() { command git -c core.autocrlf=false -c commit.gpgsign=false -c user.name="Lab Learner" -c user.email="learner@brewbase.example" "$@"; }

if ! command git filter-repo --version >/dev/null 2>&1; then
  echo "git filter-repo is not installed; trying to install it"
  if command -v apt-get >/dev/null && sudo -n true 2>/dev/null; then
    sudo apt-get install -y -qq git-filter-repo >/dev/null
  else
    python3 -m pip install --user --quiet git-filter-repo || { echo "install git-filter-repo first (see README)"; exit 1; }
  fi
fi

cd "$WORK/brewbase-ops"
echo "== Evidence"
git status --short
git reflog -n 10

echo "== Problem 1: commits lost by 'reset --hard origin/main' - HEAD@{1} is the commit before the reset"
git log -g -1 --format='%gd %gs' 'HEAD@{0}'
git branch rescue/main 'HEAD@{1}'                     # name it first, so it cannot get lost again
git log --oneline main..rescue/main
git merge --ff-only rescue/main
git branch -d rescue/main

echo "== Problem 2: the deleted branch - its tip is the reflog entry just before we left it"
reflog=$(git reflog --format='%gs')                  # save it first: grep -m1 would cut the pipe short
line=$(grep -n -m1 'checkout: moving from feature/loyalty-points to main' <<<"$reflog" | cut -d: -f1)
tip=$(git rev-parse "HEAD@{$line}")                    # line N is HEAD@{N-1}; the older entry is HEAD@{N}
git log --oneline -3 "$tip"
git branch feature/loyalty-points "$tip"

echo "== Untracked leftovers: preview, then delete (ignored files such as run.log are kept)"
git clean -n -d
git clean -f -d

echo "== Problem 3: find the regression with bisect run, then revert it"
git bisect start main v1.0.0
git bisect run bash ../tools/test-price.sh
bad=$(git rev-parse refs/bisect/bad)
git bisect reset
echo "first bad commit: $bad $(git log -1 --format=%s "$bad")" | tee ../bisect-result.txt
git revert --no-edit "$bad"
bash ../tools/test-price.sh
git push origin main feature/loyalty-points

echo "== Problem 4: the token. Rotation happens first, outside Git (recorded in the incident note)."
git log -S "$TOKEN" --oneline --all
cd "$WORK"
rm -rf cleanup
command git clone -q --no-local shared.git cleanup     # filter-repo wants a fresh clone
printf '%s==>***REMOVED-AND-ROTATED***\n' "$TOKEN" > token-replacements.txt
cd cleanup
git filter-repo --replace-text ../token-replacements.txt
git branch -a
git log -S "$TOKEN" --oneline --all                   # prints nothing now
git remote add origin ../shared.git
git push --force origin --all
git push --force origin --tags
cd "$WORK"
rm -f token-replacements.txt
rm -rf brewbase-ops cleanup                            # the old clone still holds the token: replace it
command git clone -q shared.git brewbase-ops
git -C brewbase-ops log --oneline -3

cat > incident-note.md <<'EOF'
# Incident BB-3107: a bad day in brewbase-ops

1. Lost commits: `git reset --hard origin/main` dropped 6 unpushed commits. Found at HEAD@{1} in the reflog,
   saved on rescue/main, fast-forwarded main, pushed.
2. Deleted branch: feature/loyalty-points recreated from the reflog entry before "checkout: moving from
   feature/loyalty-points to main"; pushed so it now has a second copy.
3. Regression: `git bisect run bash ../tools/test-price.sh` between v1.0.0 and main found
   "refactor(price): simplify tax arithmetic" (truncated GST instead of rounding). Reverted with git revert.
4. Leaked token: the staging API token must be ROTATED (revoked and replaced) by its owner first - that is the
   real fix. Then history was rewritten with git filter-repo --replace-text in a fresh clone and force-pushed.
   Limits: other clones, forks, CI caches and any copy someone made still contain it; everyone must re-clone.
Prevention: push work daily; never `reset --hard` without checking `git status` and `git log origin/main..`;
secret scanning before push (C21); a test for rounding in CI.
EOF
echo "incident note written"
