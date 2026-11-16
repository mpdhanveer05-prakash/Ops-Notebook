#!/usr/bin/env bash
# C12-LAB08 cleanup: remove lab containers, images and the working folder.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab08}"
if command -v docker >/dev/null 2>&1; then
  docker rm -f c12-lab08-inventory >/dev/null 2>&1 || true
  docker rmi -f c12-lab08/inventory:single c12-lab08/inventory:multi >/dev/null 2>&1 || true
fi
case "$LAB_DIR" in
  */c12-lab08|*/c12-lab08/) rm -rf "$LAB_DIR"; echo "Removed $LAB_DIR" ;;
  *) echo "Refusing to delete $LAB_DIR (not a c12-lab08 folder)"; exit 1 ;;
esac
