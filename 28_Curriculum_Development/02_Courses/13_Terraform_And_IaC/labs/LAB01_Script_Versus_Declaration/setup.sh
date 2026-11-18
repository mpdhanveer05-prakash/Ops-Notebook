#!/usr/bin/env bash
# C13-LAB01 setup: creates ~/c13-lab01 with the script and the configuration; installs pinned tools only if INSTALL_TOOLS=1.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab01}"
. "$HERE/files/lib.sh"
install_tools
find_tools
need_docker
mkdir -p "$LAB_DIR/script" "$LAB_DIR/decl"
cp "$HERE/files/brewbase.sh" "$LAB_DIR/script/brewbase.sh"
chmod +x "$LAB_DIR/script/brewbase.sh"
cp "$HERE/files/main.tf" "$LAB_DIR/decl/main.tf"
echo "Lab folder: $LAB_DIR  (tool: $TF; available: $TOOLS)"
echo "Next: follow README.md, or run solution.sh"
