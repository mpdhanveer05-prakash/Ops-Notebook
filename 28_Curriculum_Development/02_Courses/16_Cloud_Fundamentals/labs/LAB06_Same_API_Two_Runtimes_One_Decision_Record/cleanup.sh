#!/usr/bin/env bash
# C16-LAB06 cleanup: removes the working folder, and the container and image if Docker was used.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab06}"
if command -v docker >/dev/null 2>&1; then
  docker rm -f c16-lab06-api >/dev/null 2>&1 || true
  docker rmi c16-lab06-orders-api >/dev/null 2>&1 || true
fi
rm -rf "$LAB_DIR"
echo "Removed $LAB_DIR"
