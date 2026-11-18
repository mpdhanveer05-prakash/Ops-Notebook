#!/usr/bin/env bash
# C11-LAB25 setup: copy the vulnerable workflows into ~/c11-lab25 (a plain folder; push it to your own GitHub fork for the manual steps).
set -euo pipefail
LAB_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab25}"
rm -rf "$LAB_DIR"; mkdir -p "$LAB_DIR"
cp -r "$LAB_SRC/files/vulnerable/." "$LAB_DIR/"
echo "workflows copied to $LAB_DIR/.github/workflows (six weaknesses). Fix them, then run: bash check.sh"
