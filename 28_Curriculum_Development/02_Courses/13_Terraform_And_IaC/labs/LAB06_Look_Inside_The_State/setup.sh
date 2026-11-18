#!/usr/bin/env bash
# C13-LAB06 setup: ~/c13-lab06/stack (network, volume, PostgreSQL container) and ~/c13-lab06/enc (a secret in a local file).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab06}"
. "$HERE/files/lib.sh"
install_tools
find_tools
need_docker
command -v jq >/dev/null || { echo "ERROR: jq is required (sudo apt install -y jq)" >&2; exit 1; }
mkdir -p "$LAB_DIR/stack" "$LAB_DIR/enc"
cp "$HERE/files/main.tf" "$LAB_DIR/stack/main.tf"
cp "$HERE/files/enc/main.tf" "$LAB_DIR/enc/main.tf"
echo "Lab folder: $LAB_DIR (tool: $TF). Follow README.md or run solution.sh."
