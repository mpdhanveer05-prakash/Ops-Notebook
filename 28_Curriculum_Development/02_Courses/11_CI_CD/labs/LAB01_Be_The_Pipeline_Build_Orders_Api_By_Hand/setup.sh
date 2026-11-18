#!/usr/bin/env bash
# C11-LAB01 setup: create ~/c11-lab01/brewbase with the orders-api stand-in in a fresh Git repository.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab01}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

need() { command -v "$1" >/dev/null 2>&1 || { echo "setup: missing tool: $1" >&2; exit 1; }; }
for t in node npm make git python3; do need "$t"; done
node_major="$(node -p 'process.versions.node.split(".")[0]')"
if [ "$node_major" -lt 22 ]; then
  echo "setup: Node.js 22 or newer is required (found $(node -v)). Install a current LTS and re-run." >&2
  exit 1
fi

mkdir -p "$LAB_DIR/brewbase"
if [ ! -d "$LAB_DIR/brewbase/orders-api" ]; then
  cp -r "$HERE/files/orders-api" "$LAB_DIR/brewbase/orders-api"
fi
cp "$HERE/files/pipeline_model.py" "$LAB_DIR/pipeline_model.py"
cd "$LAB_DIR/brewbase"
if [ ! -d .git ]; then
  git init -q -b main
  git -c user.name="Lab Learner" -c user.email="learner@example.invalid" add -A
  git -c user.name="Lab Learner" -c user.email="learner@example.invalid" commit -q -m "orders-api starting point"
fi
echo "setup: ready in $LAB_DIR/brewbase (node $(node -v), npm $(npm -v), $(make --version | head -1))"
