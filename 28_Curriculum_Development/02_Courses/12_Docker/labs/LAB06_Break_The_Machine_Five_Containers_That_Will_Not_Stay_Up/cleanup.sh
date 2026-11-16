#!/usr/bin/env bash
# C12-LAB06 cleanup: stop the project, remove its images and the working folder.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab06}"
if command -v docker >/dev/null 2>&1 && [ -f "$LAB_DIR/compose.yaml" ]; then
  docker compose -f "$LAB_DIR/compose.yaml" down --remove-orphans --rmi local >/dev/null 2>&1 || true
fi
case "$LAB_DIR" in
  */c12-lab06|*/c12-lab06/) rm -rf "$LAB_DIR"; echo "Removed $LAB_DIR" ;;
  *) echo "Refusing to delete $LAB_DIR (not a c12-lab06 folder)"; exit 1 ;;
esac
