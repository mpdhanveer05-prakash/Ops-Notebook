#!/usr/bin/env bash
# C05-LAB15 setup: starter brewctl project (modules from earlier lessons, empty CLI), mock orders-api, contract script, venv.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C05_LAB15_DIR:-$HOME/c05-lab15}
PYTHON=${PYTHON:-python3}
mkdir -p "$base"
if [[ ! -d $base/brewctl ]]; then
  cp -r "$here/files/start" "$base/brewctl"
fi
cp "$here/files/mock_orders_api.py" "$here/files/contract.sh" "$base/"
cd "$base/brewctl"
[[ -d .venv ]] || "$PYTHON" -m venv .venv
if [[ -x .venv/bin/python ]]; then py=.venv/bin/python; else py=.venv/Scripts/python.exe; fi
"$py" -m pip install --quiet --disable-pip-version-check -e ".[typer]"
echo "brewctl starter ready in $base/brewctl"
echo "activate with: source $base/brewctl/.venv/bin/activate   (Git Bash on Windows: .venv/Scripts/activate)"
