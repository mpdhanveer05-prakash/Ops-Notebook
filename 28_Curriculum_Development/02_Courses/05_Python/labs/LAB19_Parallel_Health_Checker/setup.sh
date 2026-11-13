#!/usr/bin/env bash
# C05-LAB19 setup: working directory with the starter healthcheck.py, the mock fleet and a venv with httpx.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C05_LAB19_DIR:-$HOME/c05-lab19}
PYTHON=${PYTHON:-python3}
mkdir -p "$base/work"
[[ -f $base/work/healthcheck.py ]] || cp "$here/files/start/healthcheck.py" "$base/work/healthcheck.py"
cp "$here/files/mock_fleet.py" "$base/mock_fleet.py"
[[ -d $base/.venv ]] || "$PYTHON" -m venv "$base/.venv"
if [[ -x $base/.venv/bin/python ]]; then py=$base/.venv/bin/python; else py=$base/.venv/Scripts/python.exe; fi
"$py" -m pip install --quiet --disable-pip-version-check httpx==0.28.1
echo "ready in $base: edit $base/work/healthcheck.py; start the mock with: $py $base/mock_fleet.py"
