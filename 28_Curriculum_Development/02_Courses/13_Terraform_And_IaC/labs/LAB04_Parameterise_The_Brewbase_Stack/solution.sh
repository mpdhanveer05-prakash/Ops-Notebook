#!/usr/bin/env bash
# C13-LAB04 reference solution: installs the parameterised files, templates and the two tfvars files.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab04}"
mkdir -p "$LAB_DIR/templates"
cp "$HERE/files/solution/main.tf" "$HERE/files/solution/variables.tf" "$HERE/files/solution/outputs.tf" "$LAB_DIR/"
cp "$HERE/files/solution/dev.tfvars" "$HERE/files/solution/test.tfvars" "$LAB_DIR/"
cp "$HERE/files/solution/templates/orders.env.tftpl" "$LAB_DIR/templates/"
echo "Installed the reference files in $LAB_DIR. Now run: bash check.sh"
