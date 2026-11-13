#!/usr/bin/env bash
# C05-LAB11 reference solution: quote the YAML values, add the missing staging value, and install
# the fixed gen.py (StrictUndefined, type checks, idempotent atomic writes, --diff). Then re-render.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab11"
cp "$here/files/solution/gen.py" "$work/gen.py"
cp "$here"/files/solution/values/*.yaml "$work/values/"
cd "$work"
for env in dev staging prod; do .venv/bin/python gen.py "$env"; done
.venv/bin/python nginx_check.py out/*/nginx-upstream.conf
