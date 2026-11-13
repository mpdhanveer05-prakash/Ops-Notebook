#!/usr/bin/env bash
# C10-LAB03 cleanup: remove the working folder.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c10-lab03}"
case "$LAB_DIR" in
  */c10-lab03|*/c10-lab03/) rm -rf "$LAB_DIR"; echo "Removed $LAB_DIR" ;;
  *) echo "Refusing to delete $LAB_DIR (not a c10-lab03 folder)"; exit 1 ;;
esac
