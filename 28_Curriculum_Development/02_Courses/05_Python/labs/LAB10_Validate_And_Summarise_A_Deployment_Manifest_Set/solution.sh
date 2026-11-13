#!/usr/bin/env bash
# C05-LAB10 reference solution: install the finished summarise.py and run it once.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab10"
cp "$here/files/solution/summarise.py" "$work/summarise.py"
cd "$work"
.venv/bin/python summarise.py manifests --schemas schemas --output summary.json || true
