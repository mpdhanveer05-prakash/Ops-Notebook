#!/usr/bin/env bash
# C16-LAB10 reference solution: copies the sample diagram and explanation into the working folder.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab10}"
cp "$HERE/files/brewbase-network.sample.mmd" "$LAB_DIR/brewbase-network.mmd"
cp "$HERE/files/explanation.sample.md" "$LAB_DIR/explanation.md"
echo "Sample answer copied to $LAB_DIR"
