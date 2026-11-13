#!/usr/bin/env bash
# C05-LAB01 setup: confirm a supported python3 exists and create the project folder ~/c05-lab01.
set -euo pipefail
work="$HOME/c05-lab01"
PY="${PYTHON:-python3}"
command -v "$PY" > /dev/null || { echo "python3 not found: install it first (sudo apt install python3)" >&2; exit 1; }
"$PY" - <<'PYEOF'
import sys
v = sys.version_info
print(f"python3 is {v.major}.{v.minor}.{v.micro} at {sys.executable}")
if v < (3, 12):
    sys.exit("Python 3.12 or newer is required for this course")
PYEOF
mkdir -p "$work"
echo "Created $work. Write hostinfo.py there (see README step 4)."
