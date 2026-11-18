#!/usr/bin/env bash
# C09-LAB03 setup.sh — create the five-commit repository for Part B
set -euo pipefail

WORKDIR="$HOME/c09-work/lab03/five-commits"

echo "==> Creating five-commit repository at $WORKDIR"
rm -rf "$WORKDIR"
mkdir -p "$WORKDIR"
cd "$WORKDIR"
git init -q
git config user.name  "Lab Setup"
git config user.email "lab@example.com"

# Commit 1: add README.md and app.py
cat > README.md <<'EOF'
# Brewbase status monitor

Displays real-time service health.
EOF
mkdir -p config
cat > app.py <<'EOF'
# version 1
print("starting")
EOF
cat > config/settings.yaml <<'EOF'
interval: 30
EOF
git add README.md app.py config/settings.yaml
git commit -q -m "chore: initial project layout"

# Commit 2: update app.py only
cat > app.py <<'EOF'
# version 2
import time
print("starting with delay")
time.sleep(1)
EOF
git add app.py
git commit -q -m "feat: add startup delay"

# Commit 3: update README.md
cat > README.md <<'EOF'
# Brewbase status monitor

Displays real-time service health for orders-api and worker.
EOF
git add README.md
git commit -q -m "docs: expand README"

# Commit 4: update app.py again
cat > app.py <<'EOF'
# version 3
import time
import sys
print("starting", file=sys.stderr)
time.sleep(1)
EOF
git add app.py
git commit -q -m "refactor: redirect startup log to stderr"

# Commit 5: update README.md again
cat > README.md <<'EOF'
# Brewbase status monitor

Displays real-time service health for orders-api, worker and inventory-api.
Configuration: config/settings.yaml
EOF
git add README.md
git commit -q -m "docs: add inventory-api to README"

echo "==> Done. Repository at $WORKDIR"
echo "    $(git log --oneline | wc -l) commits on branch $(git branch --show-current)"
