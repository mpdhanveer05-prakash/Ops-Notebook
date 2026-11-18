#!/usr/bin/env bash
# C11-LAB05 reference solution: install the e2e workflow.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab05}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cp "$HERE/files/e2e.yml" "$LAB_DIR/brewbase/.github/workflows/e2e.yml"
echo "solution: wrote .github/workflows/e2e.yml"
