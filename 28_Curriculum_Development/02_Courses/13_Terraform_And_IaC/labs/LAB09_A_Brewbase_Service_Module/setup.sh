#!/usr/bin/env bash
# C13-LAB09 setup: an empty Git repository for the module (~/c13-lab09/module-repo) and the root configuration that will consume it.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab09}"
. "$HERE/files/lib.sh"
install_tools
find_tools
need_docker
command -v git >/dev/null || { echo "ERROR: git is required" >&2; exit 1; }
mkdir -p "$LAB_DIR/module-repo" "$LAB_DIR/root"
if [ ! -d "$LAB_DIR/module-repo/.git" ]; then git -C "$LAB_DIR/module-repo" init -q -b main; fi
sed "s#__REPO__#$LAB_DIR/module-repo#" "$HERE/files/root/main.tf.tmpl" > "$LAB_DIR/root/main.tf"
echo "Lab folder: $LAB_DIR (tool: $TF)."
echo "Write the module in module-repo/, commit and tag v1.0.0; then run init and apply in root/."
