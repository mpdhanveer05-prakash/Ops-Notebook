#!/usr/bin/env bash
# C11-LAB25 reference solution: replace the workflows with the hardened versions.
set -euo pipefail
LAB_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab25}"
rm -rf "$LAB_DIR/.github"
cp -r "$LAB_SRC/files/solution/.github" "$LAB_DIR/.github"
echo "hardened workflows installed in $LAB_DIR/.github/workflows"
