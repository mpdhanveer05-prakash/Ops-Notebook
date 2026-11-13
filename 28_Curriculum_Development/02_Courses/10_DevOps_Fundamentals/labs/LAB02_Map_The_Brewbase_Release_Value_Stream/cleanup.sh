#!/usr/bin/env bash
# C10-LAB02 cleanup: remove the working folder.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c10-lab02}"
case "$LAB_DIR" in
  */c10-lab02|*/c10-lab02/) rm -rf "$LAB_DIR"; echo "Removed $LAB_DIR" ;;
  *) echo "Refusing to delete $LAB_DIR (not a c10-lab02 folder)"; exit 1 ;;
esac
