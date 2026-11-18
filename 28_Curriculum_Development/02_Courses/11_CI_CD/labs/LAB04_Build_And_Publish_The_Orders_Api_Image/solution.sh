#!/usr/bin/env bash
# C11-LAB04 reference solution: install the image workflow and run the tag-policy script.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab04}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cp "$HERE/files/orders-api-image.yml" "$LAB_DIR/brewbase/.github/workflows/orders-api-image.yml"
PY=python3; command -v python3 >/dev/null 2>&1 && python3 -c 'import sys' >/dev/null 2>&1 || PY=python
"$PY" "$LAB_DIR/tools/version_tags.py"
echo "solution: workflow installed"
