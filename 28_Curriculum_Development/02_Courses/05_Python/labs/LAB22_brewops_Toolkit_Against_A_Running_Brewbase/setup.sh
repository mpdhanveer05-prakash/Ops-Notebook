#!/usr/bin/env bash
# C05-LAB22 setup: copy the brewops starter to ~/c05-lab22/brewops, create its virtual environment with pinned tools
# and prepare a local wheelhouse so the final "install from the wheel" step works offline.
# Needs network access once (pip install of pinned packages from PyPI). No Docker needed: the mock Brewbase is a Python file.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C05_LAB22_DIR:-$HOME/c05-lab22}
PYTHON=${PYTHON:-python3}
mkdir -p "$base"
if [[ ! -d $base/brewops ]]; then
  cp -r "$here/files/start" "$base/brewops"
fi
cd "$base/brewops"
[[ -d .venv ]] || "$PYTHON" -m venv .venv
if [[ -x .venv/bin/python ]]; then py=.venv/bin/python; else py=.venv/Scripts/python.exe; fi
"$py" -m pip install --quiet --disable-pip-version-check -r "$here/files/requirements.txt"
"$py" -m pip install --quiet --disable-pip-version-check --no-deps --no-build-isolation -e .
"$py" -m pip wheel --quiet --disable-pip-version-check -w "$base/wheelhouse" requests==2.34.2
echo "brewops starter ready in $base/brewops; activate with: source $base/brewops/.venv/bin/activate"
echo "start the mock Brewbase in another terminal: python3 $here/files/mock_brewbase.py"
