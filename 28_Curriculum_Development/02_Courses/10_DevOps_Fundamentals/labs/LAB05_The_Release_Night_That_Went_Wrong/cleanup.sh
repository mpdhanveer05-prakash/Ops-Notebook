#!/usr/bin/env bash
# C10-LAB05 cleanup: removes the working folder.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c10-lab05}"
rm -rf "$LAB_DIR"
echo "Removed $LAB_DIR"
