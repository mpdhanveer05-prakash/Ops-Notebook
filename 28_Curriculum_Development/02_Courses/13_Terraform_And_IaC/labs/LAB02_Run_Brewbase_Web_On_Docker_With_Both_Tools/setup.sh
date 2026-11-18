#!/usr/bin/env bash
# C13-LAB02 setup: creates ~/c13-lab02/terraform and ~/c13-lab02/opentofu with a skeleton main.tf in the first.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab02}"
. "$HERE/files/lib.sh"
install_tools
find_tools
need_docker
mkdir -p "$LAB_DIR/terraform" "$LAB_DIR/opentofu"
cp "$HERE/files/skeleton_main.tf" "$LAB_DIR/terraform/main.tf"
echo "Lab folder: $LAB_DIR (tools found: $TOOLS)"
echo "Write terraform/main.tf, then copy it to opentofu/main.tf. Check with: bash check.sh"
