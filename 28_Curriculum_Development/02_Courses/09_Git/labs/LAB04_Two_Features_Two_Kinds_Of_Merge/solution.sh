#!/usr/bin/env bash
# C09-LAB04 solution.sh — complete all three merge tasks automatically
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
bash "$SCRIPT_DIR/setup.sh"

cd "$HOME/c09-work/lab04/brewbase-week"

echo "==> Task 1: fast-forward merge"
git switch -c feature/timestamp-logging -q
echo 'echo "$(date): worker started"' >> worker.sh
git add worker.sh
git commit -q -m "feat: add timestamp logging to worker"
git switch main -q
git merge feature/timestamp-logging -q

echo "==> Task 2: --no-ff merge"
echo "LOG_LEVEL=info" >> config/app.conf
git add config/app.conf
git commit -q -m "config: set log level"
git switch -c feature/retry-logic -q
echo "MAX_RETRIES=3" >> config/app.conf
git add config/app.conf
git commit -q -m "feat: add retry limit to config"
git switch main -q
git merge --no-ff feature/retry-logic -q -m "merge: add retry logic"

echo "==> Task 3: three-way merge with conflict"
sed -i 's/timeout=10/timeout=60/' config/app.conf
git add config/app.conf
git commit -q -m "config: raise timeout to 60s"
git switch -c feature/health-endpoint -q
sed -i 's/timeout=60/timeout=30/' config/app.conf
git add config/app.conf
git commit -q -m "feat: lower timeout for health checks"
git switch main -q
# Merge will fail with conflict — resolve it programmatically
git merge feature/health-endpoint || true
# Replace conflict block with timeout=45
sed -i '/<<<<<<</,/>>>>>>>/c\timeout=45' config/app.conf
git add config/app.conf
git commit -q -m "merge: resolve timeout conflict at 45s"

echo "==> Cleanup: delete merged branches"
git branch -d feature/timestamp-logging feature/retry-logic feature/health-endpoint

echo "==> Done."
git log --oneline --graph --all --decorate
