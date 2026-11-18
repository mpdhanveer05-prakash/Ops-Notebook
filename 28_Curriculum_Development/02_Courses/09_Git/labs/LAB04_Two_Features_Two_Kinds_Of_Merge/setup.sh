#!/usr/bin/env bash
# C09-LAB04 setup.sh — create the initial brewbase-week repository
set -euo pipefail

WORKDIR="$HOME/c09-work/lab04/brewbase-week"

echo "==> Creating brewbase-week repository at $WORKDIR"
rm -rf "$WORKDIR"
mkdir -p "$WORKDIR"
cd "$WORKDIR"
git init -q
git config user.name  "Lab Setup"
git config user.email "lab@example.com"

mkdir -p config
echo "timeout=10" > config/app.conf
echo '{"name": "brewbase-ops", "version": "1.0.0"}' > package.json
git add config/app.conf package.json
git commit -q -m "Initial: base configuration"

echo "echo 'worker starting'" > worker.sh
chmod +x worker.sh
git add worker.sh
git commit -q -m "Add worker startup script"

echo "==> Done. Repository ready at $WORKDIR"
echo "    Branch: $(git branch --show-current)"
echo "    Commits: $(git log --oneline | wc -l | tr -d ' ')"
