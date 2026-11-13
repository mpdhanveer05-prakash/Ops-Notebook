#!/usr/bin/env bash
# C10-LAB05 check: PASS/FAIL lines, exits non-zero if anything fails.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c10-lab05}"
PYTHON="${PYTHON:-python3}"
"$PYTHON" -c "import sys" >/dev/null 2>&1 || PYTHON=python
exec "$PYTHON" "$LAB_DIR/check_summary.py" "$LAB_DIR"
