#!/usr/bin/env bash
# C13-LAB02 reference solution: installs the finished configuration in both folders. check.sh runs the workflow itself.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab02}"
mkdir -p "$LAB_DIR/terraform" "$LAB_DIR/opentofu"
cp "$HERE/files/solution_main.tf" "$LAB_DIR/terraform/main.tf"
cp "$HERE/files/solution_main.tf" "$LAB_DIR/opentofu/main.tf"
echo "Installed main.tf in terraform/ and opentofu/. Now run: bash check.sh"
