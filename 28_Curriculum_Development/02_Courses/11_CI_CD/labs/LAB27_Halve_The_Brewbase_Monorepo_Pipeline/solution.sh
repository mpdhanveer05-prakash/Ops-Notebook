#!/usr/bin/env bash
# C11-LAB27 reference solution (local part): install the optimised workflow and print the modelled comparison.
set -euo pipefail
PY=python3; "$PY" -c pass >/dev/null 2>&1 || PY=python
LAB_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab27}"
cp "$LAB_SRC/files/solution/.github/workflows/monorepo.yml" "$LAB_DIR/.github/workflows/monorepo.yml"
cd "$LAB_DIR"
"$PY" critical_path.py model/baseline.json model/optimised.json --compare
"$PY" critical_path.py model/baseline.json model/optimised.json --compare --changed web
cat > RESULTS.md <<'MD'
# Before and after (replace with your measured numbers and run links)

| Scenario | Before (min) | After (min) | Run links |
|---|---|---|---|
| Full run | 25 (model) | 7 (model) | add your own run URLs |
| Change to web only | 25 (model) | 3 (model) | add your own run URLs |
MD
