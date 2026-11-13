#!/usr/bin/env bash
# C10-LAB06 cleanup: removes the working folder.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c10-lab06}"
rm -rf "$LAB_DIR"
echo "Removed $LAB_DIR"
