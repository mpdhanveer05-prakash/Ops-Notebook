#!/usr/bin/env bash
# C11-LAB02 cleanup: remove the local practice folder. (Delete the GitHub repository yourself if you created one.)
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab02}"
rm -rf "$LAB_DIR"
echo "cleanup: removed $LAB_DIR"
