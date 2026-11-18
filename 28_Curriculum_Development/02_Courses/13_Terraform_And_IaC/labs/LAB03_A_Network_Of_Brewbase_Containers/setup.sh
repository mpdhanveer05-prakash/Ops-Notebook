#!/usr/bin/env bash
# C13-LAB03 setup: ~/c13-lab03/count holds the given count-based version; ~/c13-lab03/foreach is yours to write.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab03}"
. "$HERE/files/lib.sh"
install_tools
find_tools
need_docker
command -v jq >/dev/null || { echo "ERROR: jq is required (sudo apt install -y jq)" >&2; exit 1; }
mkdir -p "$LAB_DIR/count" "$LAB_DIR/foreach"
cp "$HERE/files/count/main.tf" "$HERE/files/count/without_cache.tfvars" "$LAB_DIR/count/"
cp "$HERE/files/foreach_skeleton.tf" "$LAB_DIR/foreach/main.tf"
echo "Lab folder: $LAB_DIR (tool: $TF). Write foreach/main.tf, then run: bash check.sh"
