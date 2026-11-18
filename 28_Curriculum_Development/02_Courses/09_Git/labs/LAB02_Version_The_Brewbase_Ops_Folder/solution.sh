#!/usr/bin/env bash
# C09-LAB02 reference solution: the commands a learner types, as a script.
# git add -p is interactive; here its answers (n, y) are piped in, which Git accepts.
set -euo pipefail
LAB="$(cd "$(dirname "$0")" && pwd)"
WORK="${C09_WORK:-$HOME/c09-work}"
DIR="$WORK/lab02"
REPO="$DIR/brewbase-ops"
cd "$REPO"

echo "== Step 2: ignore rules first, then prove them"
cat > .gitignore <<'EOF'
# Runtime output and local secrets never go into Git
logs/
*.log
tmp/
.env
*.swp
EOF
git init -q -b main      # -b is only needed if init.defaultBranch is not set (C09-LAB01)
# The lab's own identity, only if this machine has none (CI); a learner already has one from C09-LAB01.
git config user.email >/dev/null || { git config user.name "Brewbase Learner"; git config user.email "learner@example.com"; }
git status --short --ignored
git check-ignore -v .env logs/orders.log bin/.check-orders.swp tmp/report-cache.json
git check-ignore -v .env.example || echo ".env.example is not ignored (correct)"

echo "== Step 3: the import commit"
git add .
git add --chmod=+x bin/check-orders bin/bb-logs     # executable on any OS
git status --short
git commit -q -m "chore: import brewbase-ops scripts and config"

echo "== Step 4: the afternoon, split into three commits"
bash "$LAB/afternoon.sh"
git status --short
git diff --stat
printf 'n\ny\n' | git add -p bin/check-orders >/dev/null   # hunk 1 (usage comment): n; hunk 2 (curl -f): y
git diff --staged
git commit -q -m "fix(check-orders): treat HTTP error responses as failures"
git add bin/bb-logs
git commit -q -m "feat(bb-logs): add --since to show only recent lines"
git add README.md bin/check-orders
git commit -q -F - <<'EOF'
docs: list the scripts and document BB_TIMEOUT

New team members could not find out what each script does or how to
make check-orders wait longer, without reading the code.
EOF
git status --short
git log --oneline --graph --decorate --all

echo "== Step 5: history questions"
root=$(git rev-list --max-parents=0 HEAD)
{
  echo "Q1=$(git log --format=%h -S'--since')"
  echo "Q2=$(git show --format= --name-only "$root" | grep -c .)"
  echo "Q3=$(git show --format= --name-only "$(git log --format=%h --grep='^fix' -1)")"
  echo "Q4=$(git log --oneline -- bin/check-orders | grep -c .)"
  echo "Q5=$(git log -1 --format=%ad --date=short "$root")"
} > "$DIR/answers.txt"
cat "$DIR/answers.txt"
