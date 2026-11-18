#!/usr/bin/env bash
# C11-LAB05 setup: ~/c11-lab05/brewbase with the stand-in services, tests and compose file.
# The hosted run and the Playwright smoke test are manual / need extra downloads (see README.md).
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab05}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for t in node git; do command -v "$t" >/dev/null 2>&1 || { echo "setup: missing tool: $t" >&2; exit 1; }; done
PY=""
for c in python3 python; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c 'import yaml' >/dev/null 2>&1; then PY="$c"; break; fi
done
[ -n "$PY" ] || { echo "setup: Python with PyYAML required (apt install python3-yaml)" >&2; exit 1; }
mkdir -p "$LAB_DIR/brewbase/.github/workflows" "$LAB_DIR/tools"
if [ ! -f "$LAB_DIR/brewbase/compose.yaml" ]; then
  for d in orders-api inventory-api worker web e2e tests contracts; do
    mkdir -p "$LAB_DIR/brewbase/$d"
    (cd "$HERE/files/$d" && tar --exclude=node_modules -cf - .) | tar -xf - -C "$LAB_DIR/brewbase/$d"
  done
  cp "$HERE/files/compose.yaml" "$LAB_DIR/brewbase/compose.yaml"
fi
cp "$HERE/files/wfcheck.py" "$LAB_DIR/tools/"
cd "$LAB_DIR/brewbase"
if [ ! -d .git ]; then
  git init -q -b main
  git -c user.name="Lab Learner" -c user.email="learner@example.invalid" add -A
  git -c user.name="Lab Learner" -c user.email="learner@example.invalid" commit -q -m "stand-in Brewbase test environment"
fi
echo "setup: ready in $LAB_DIR/brewbase"
