#!/usr/bin/env bash
# C16-LAB07 cleanup: removes the working folder. If you launched a VM, delete it yourself: multipass delete brewbase-web --purge
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab07}"
rm -rf "$LAB_DIR"
echo "Removed $LAB_DIR"
