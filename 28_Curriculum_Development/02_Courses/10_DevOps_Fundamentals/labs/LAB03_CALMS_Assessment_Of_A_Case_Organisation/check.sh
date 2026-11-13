#!/usr/bin/env bash
# C10-LAB03 check: validates scores.csv, westrum.md and improvements.csv. Prints PASS/FAIL lines.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c10-lab03}"
if python3 -c 'import sys' >/dev/null 2>&1; then PY=python3; else PY=python; fi
if [ ! -f "$LAB_DIR/case_file.md" ]; then echo "FAIL run setup.sh first"; exit 1; fi
"$PY" "$HERE/files/validate.py" "$LAB_DIR" "$LAB_DIR/case_file.md" | tr -d '\r'
RC=${PIPESTATUS[0]}
if [ "$RC" -eq 0 ]; then echo "All checks passed"; else echo "Some checks failed"; fi
exit "$RC"
