#!/usr/bin/env bash
# C12-LAB05 cleanup: removes only the c12-lab05 images and the working folder. The node base image is kept.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab05}"
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  docker image rm c12-lab05:derived c12-lab05:copy >/dev/null 2>&1 || true
fi
case "$LAB_DIR" in
  *c12-lab05) rm -rf "$LAB_DIR" ;;
  *) echo "refusing to delete $LAB_DIR (name must end in c12-lab05)" ;;
esac
find "$(dirname "${BASH_SOURCE[0]}")" -name __pycache__ -type d -prune -exec rm -rf {} + 2>/dev/null || true
echo "cleaned"
