#!/usr/bin/env bash
# C11-LAB02 setup: create ~/c11-lab02/brewbase-actions (a Git repository) and the local check helpers.
# The hosted part of the lab (pushing to GitHub and watching the run) is manual; see README.md.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab02}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

command -v git >/dev/null 2>&1 || { echo "setup: git is required" >&2; exit 1; }
PY=""
for c in python3 python; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c 'import sys' >/dev/null 2>&1; then PY="$c"; break; fi
done
[ -n "$PY" ] || { echo "setup: python3 is required" >&2; exit 1; }
if ! "$PY" -c 'import yaml' >/dev/null 2>&1; then
  echo "setup: PyYAML missing, trying: sudo apt-get install -y python3-yaml"
  sudo -n apt-get install -y python3-yaml >/dev/null 2>&1 || { echo "setup: install PyYAML (apt install python3-yaml) and re-run" >&2; exit 1; }
fi

mkdir -p "$LAB_DIR/brewbase-actions/.github/workflows" "$LAB_DIR/tools"
cp "$HERE/files/wfcheck.py" "$HERE/files/check_workflow.py" "$LAB_DIR/tools/"
cd "$LAB_DIR/brewbase-actions"
if [ ! -d .git ]; then
  git init -q -b main
  printf '# brewbase-actions\n\nC11-LAB02 practice repository.\n' > README.md
  git -c user.name="Lab Learner" -c user.email="learner@example.invalid" add -A
  git -c user.name="Lab Learner" -c user.email="learner@example.invalid" commit -q -m "start"
fi
echo "setup: ready in $LAB_DIR/brewbase-actions"
