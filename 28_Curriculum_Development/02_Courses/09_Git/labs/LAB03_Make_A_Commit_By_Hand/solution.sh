#!/usr/bin/env bash
# C09-LAB03 solution.sh — complete all three parts automatically
set -euo pipefail

echo "==> Part A: build two commits with plumbing"
mkdir -p "$HOME/c09-work/lab03/plumbing"
cd "$HOME/c09-work/lab03/plumbing"
git init -q
git config user.name  "Lab Solution"
git config user.email "lab@example.com"

BLOB=$(printf 'orders: healthy\n' | git hash-object --stdin -w)
git update-index --add --cacheinfo 100644,"$BLOB",status.txt
TREE1=$(git write-tree)
C1=$(GIT_AUTHOR_NAME="Lab Solution" GIT_AUTHOR_EMAIL="lab@example.com" \
     GIT_COMMITTER_NAME="Lab Solution" GIT_COMMITTER_EMAIL="lab@example.com" \
     git commit-tree "$TREE1" -m "chore: initial status")
BLOB2=$(printf 'orders: healthy\nworker: running\n' | git hash-object --stdin -w)
git update-index --add --cacheinfo 100644,"$BLOB2",status.txt
TREE2=$(git write-tree)
C2=$(GIT_AUTHOR_NAME="Lab Solution" GIT_AUTHOR_EMAIL="lab@example.com" \
     GIT_COMMITTER_NAME="Lab Solution" GIT_COMMITTER_EMAIL="lab@example.com" \
     git commit-tree "$TREE2" -p "$C1" -m "feat: add worker status")
git update-ref refs/heads/main "$C2"
echo "    Plumbing repo: $(git log --oneline | wc -l | tr -d ' ') commits"

echo "==> Part B: set up and reverse-engineer the five-commit repository"
cd "$(dirname "$0")"
bash setup.sh

cd "$HOME/c09-work/lab03/five-commits"
Q1=$(git ls-tree "$(git cat-file -p "$(git rev-parse HEAD~2)" | grep '^tree' | awk '{print $2}')" README.md | awk '{print $3}')
Q2=$(for rev in HEAD HEAD~1 HEAD~2 HEAD~3 HEAD~4; do
  T=$(git cat-file -p "$(git rev-parse $rev)" | grep '^tree' | awk '{print $2}')
  git ls-tree "$T" README.md | awk '{print $3}'
done | sort -u | wc -l | tr -d ' ')
Q3=$(git rev-parse HEAD^{tree})
Q4=$(git ls-tree "$Q3" | wc -l | tr -d ' ')
Q5=$(git cat-file -p "$(git rev-parse HEAD~3)" | grep '^parent' | awk '{print $2}')
mkdir -p "$HOME/c09-work/lab03"
cat > "$HOME/c09-work/lab03/answers.txt" <<EOF
Q1=$Q1
Q2=$Q2
Q3=$Q3
Q4=$Q4
Q5=$Q5
EOF
echo "    answers.txt written"

echo "==> Part C: detached HEAD and recovery"
git switch --detach HEAD~1 -q
echo "extra line" >> README.md
git add README.md
git commit -q -m "test: detached experiment"
git switch -c recovery -q
echo "    recovery branch: $(git log --oneline recovery | wc -l | tr -d ' ') commits"

echo "==> Solution complete."
