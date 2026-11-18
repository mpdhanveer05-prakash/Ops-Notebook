#!/usr/bin/env bash
# C13-LAB04 setup: ~/c13-lab04 gets the hard-coded starting stack as main.tf (you parameterise it).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab04}"
. "$HERE/files/lib.sh"
install_tools
find_tools
need_docker
command -v jq >/dev/null || { echo "ERROR: jq is required (sudo apt install -y jq)" >&2; exit 1; }
mkdir -p "$LAB_DIR"
cp "$HERE/files/start_main.tf" "$LAB_DIR/main.tf"
echo "Lab folder: $LAB_DIR (tool: $TF). Parameterise main.tf, or run solution.sh to install the reference files."
