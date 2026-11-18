#!/usr/bin/env bash
# C11-LAB04 setup: ~/c11-lab04/brewbase with orders-api (including a Dockerfile) and helper tools.
# Pushing to GHCR needs a GitHub account and is manual; the local part builds the image with Docker if available.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab04}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
command -v git >/dev/null 2>&1 || { echo "setup: git required" >&2; exit 1; }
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
cp "$HERE/files/wfcheck.py" "$HERE/files/version_tags.py" "$LAB_DIR/tools/"
cd "$LAB_DIR/brewbase"
if [ ! -d .git ]; then
  git init -q -b main
  git -c user.name="Lab Learner" -c user.email="learner@example.invalid" add -A
  git -c user.name="Lab Learner" -c user.email="learner@example.invalid" commit -q -m "orders-api with Dockerfile"
fi
echo "setup: ready in $LAB_DIR/brewbase"
