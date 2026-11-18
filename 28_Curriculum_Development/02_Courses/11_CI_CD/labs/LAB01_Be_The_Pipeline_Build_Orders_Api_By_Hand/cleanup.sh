#!/usr/bin/env bash
# C11-LAB01 cleanup: remove the lab folder and temporary logs.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab01}"
rm -rf "$LAB_DIR"
rm -f /tmp/c11-lab01-*
echo "cleanup: removed $LAB_DIR"
