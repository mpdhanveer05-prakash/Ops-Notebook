#!/usr/bin/env bash
# C16-LAB10 check: runs the review checklist on your diagram and explanation. Exits non-zero on any FAIL.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab10}"
PYTHON="${PYTHON:-python3}"
"$PYTHON" -c "import sys" >/dev/null 2>&1 || PYTHON=python
exec "$PYTHON" "$LAB_DIR/review_diagram.py" "$LAB_DIR/brewbase-network.mmd" "$LAB_DIR/explanation.md"
