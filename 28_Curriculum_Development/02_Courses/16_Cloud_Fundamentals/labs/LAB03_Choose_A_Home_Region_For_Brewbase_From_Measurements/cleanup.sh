#!/usr/bin/env bash
# C16-LAB03 cleanup: remove the working folder. Nothing exists in any cloud account.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab03}"
case "$LAB_DIR" in
  */c16-lab03|*/c16-lab03/) rm -rf "$LAB_DIR"; echo "Removed $LAB_DIR" ;;
  *) echo "Refusing to delete $LAB_DIR (not a c16-lab03 folder)"; exit 1 ;;
esac
