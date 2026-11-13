#!/usr/bin/env bash
# C16-LAB02 cleanup: remove the working folder.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab02}"
case "$LAB_DIR" in
  */c16-lab02|*/c16-lab02/) rm -rf "$LAB_DIR"; echo "Removed $LAB_DIR" ;;
  *) echo "Refusing to delete $LAB_DIR (not a c16-lab02 folder)"; exit 1 ;;
esac
