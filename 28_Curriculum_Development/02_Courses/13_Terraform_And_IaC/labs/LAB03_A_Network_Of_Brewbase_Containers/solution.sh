#!/usr/bin/env bash
# C13-LAB03 reference solution: installs the for_each version and the tfvars file that removes the middle service.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab03}"
mkdir -p "$LAB_DIR/foreach" "$LAB_DIR/count"
cp "$HERE/files/foreach/main.tf" "$HERE/files/foreach/without_cache.tfvars" "$LAB_DIR/foreach/"
cp "$HERE/files/count/main.tf" "$HERE/files/count/without_cache.tfvars" "$LAB_DIR/count/"
echo "Installed the reference for_each version. Now run: bash check.sh"
