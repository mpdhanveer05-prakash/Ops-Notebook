#!/usr/bin/env bash
# C16-LAB10 cleanup: removes the working folder. Copy your diagram and explanation elsewhere first if you want to keep them.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab10}"
rm -rf "$LAB_DIR"
echo "Removed $LAB_DIR"
