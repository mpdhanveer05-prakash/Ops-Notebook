#!/usr/bin/env bash
# C05-LAB16 setup: copy brewctl 0.4.0 to ~/c05-lab16/brewctl and create its virtual environment with pinned test tools.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C05_LAB16_DIR:-$HOME/c05-lab16}
PYTHON=${PYTHON:-python3}
mkdir -p "$base"
if [[ ! -d $base/brewctl ]]; then
  cp -r "$here/files/brewctl" "$base/brewctl"
fi
cd "$base/brewctl"
[[ -d .venv ]] || "$PYTHON" -m venv .venv
if [[ -x .venv/bin/python ]]; then py=.venv/bin/python; else py=.venv/Scripts/python.exe; fi
"$py" -m pip install --quiet --disable-pip-version-check -r "$here/files/requirements-test.txt"
"$py" -m pip install --quiet --disable-pip-version-check --no-deps -e .
echo "brewctl ready in $base/brewctl; activate with: source $base/brewctl/.venv/bin/activate"
