#!/usr/bin/env bash
# C12-LAB09 cleanup: remove the registry container, the builder and the working folder.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab09}"
if command -v docker >/dev/null 2>&1; then
  docker rm -f c12-lab09-registry >/dev/null 2>&1 || true
  docker buildx rm c12-lab09-builder >/dev/null 2>&1 || true
fi
case "$LAB_DIR" in
  */c12-lab09|*/c12-lab09/) rm -rf "$LAB_DIR"; echo "Removed $LAB_DIR" ;;
  *) echo "Refusing to delete $LAB_DIR (not a c12-lab09 folder)"; exit 1 ;;
esac
