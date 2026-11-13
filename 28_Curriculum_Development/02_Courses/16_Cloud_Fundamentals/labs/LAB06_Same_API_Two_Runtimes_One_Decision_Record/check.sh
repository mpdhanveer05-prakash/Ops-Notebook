#!/usr/bin/env bash
# C16-LAB06 check: PASS/FAIL lines, non-zero exit on any failure.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab06}"
PYTHON="${PYTHON:-python3}"
"$PYTHON" -c "" >/dev/null 2>&1 || PYTHON=python
"$PYTHON" "$LAB_DIR/check_adr.py" "$LAB_DIR/adr.md" "$LAB_DIR/measurements.csv"
