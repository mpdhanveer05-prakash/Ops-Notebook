#!/usr/bin/env bash
# C12-LAB10 cleanup: remove the lab container, image and working folder.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab10}"
if command -v docker >/dev/null 2>&1; then
  docker rm -f c12-lab10-orders >/dev/null 2>&1 || true
  docker rmi -f c12-lab10/orders:ci >/dev/null 2>&1 || true
fi
case "$LAB_DIR" in
  */c12-lab10|*/c12-lab10/) rm -rf "$LAB_DIR"; echo "Removed $LAB_DIR" ;;
  *) echo "Refusing to delete $LAB_DIR (not a c12-lab10 folder)"; exit 1 ;;
esac
