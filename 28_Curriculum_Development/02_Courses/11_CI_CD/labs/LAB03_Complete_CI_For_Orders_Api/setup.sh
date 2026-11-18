#!/usr/bin/env bash
# C11-LAB03 setup: ~/c11-lab03/brewbase with the orders-api stand-in and an empty workflows folder.
# Pushing to GitHub, the run graph, cache hits and branch protection are manual (see README.md).
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab03}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for t in node npm git; do command -v "$t" >/dev/null 2>&1 || { echo "setup: missing tool: $t" >&2; exit 1; }; done
[ "$(node -p 'process.versions.node.split(".")[0]')" -ge 22 ] || { echo "setup: Node.js 22 or newer required" >&2; exit 1; }
PY=""
for c in python3 python; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c 'import yaml' >/dev/null 2>&1; then PY="$c"; break; fi
done
[ -n "$PY" ] || { echo "setup: Python with PyYAML required (apt install python3-yaml)" >&2; exit 1; }
mkdir -p "$LAB_DIR/brewbase/.github/workflows" "$LAB_DIR/tools"
if [ ! -d "$LAB_DIR/brewbase/orders-api" ]; then
  mkdir "$LAB_DIR/brewbase/orders-api"
  (cd "$HERE/files/orders-api" && tar --exclude=node_modules -cf - .) | tar -xf - -C "$LAB_DIR/brewbase/orders-api"
fi
cp "$HERE/files/wfcheck.py" "$LAB_DIR/tools/"
cd "$LAB_DIR/brewbase"
if [ ! -d .git ]; then
  git init -q -b main
  git -c user.name="Lab Learner" -c user.email="learner@example.invalid" add -A
  git -c user.name="Lab Learner" -c user.email="learner@example.invalid" commit -q -m "orders-api starting point"
fi
echo "setup: ready in $LAB_DIR/brewbase"
