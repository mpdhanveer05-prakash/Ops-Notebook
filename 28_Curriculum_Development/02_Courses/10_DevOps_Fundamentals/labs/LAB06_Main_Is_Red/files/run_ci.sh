#!/usr/bin/env bash
# Runs locally exactly what .github/workflows/ci.yml runs: the unit tests. Exit code 0 means green.
set -uo pipefail
export PYTHONDONTWRITEBYTECODE=1   # stale .pyc files must not hide a change when you switch commits
PY="${PYTHON:-python3}"
"$PY" -c "import sys" >/dev/null 2>&1 || PY=python
cd "$(dirname "${BASH_SOURCE[0]}")"
exec "$PY" -m unittest discover -s tests -v
