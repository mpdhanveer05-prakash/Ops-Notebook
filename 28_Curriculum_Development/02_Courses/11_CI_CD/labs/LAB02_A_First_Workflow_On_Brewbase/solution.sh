#!/usr/bin/env bash
# C11-LAB02 reference solution: install the workflow file into the practice repository.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab02}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p "$LAB_DIR/brewbase-actions/.github/workflows"
cp "$HERE/files/solution_hello.yml" "$LAB_DIR/brewbase-actions/.github/workflows/hello.yml"
cp "$HERE/files/solution_skeleton.yml" "$LAB_DIR/brewbase-actions/.github/workflows/skeleton.yml"
echo "solution: wrote .github/workflows/hello.yml and skeleton.yml"
