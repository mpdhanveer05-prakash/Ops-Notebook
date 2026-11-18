#!/usr/bin/env bash
# C11-LAB03 reference solution: install the workflow, then run the same commands the jobs run.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab03}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cp "$HERE/files/orders-api-ci.yml" "$LAB_DIR/brewbase/.github/workflows/orders-api-ci.yml"
cd "$LAB_DIR/brewbase/orders-api"
npm ci --no-audit --no-fund
npm run lint
npm run format:check
npm run test:ci
echo "solution: workflow installed and the local equivalents of lint and unit jobs passed"
