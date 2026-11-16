#!/usr/bin/env bash
# C12-LAB15 cleanup: stops the stack, removes its volumes, the image and the working folder.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab15}"
if [ -f "$LAB_DIR/compose.yaml" ]; then
  (cd "$LAB_DIR" && docker compose down -v --remove-orphans) >/dev/null 2>&1 || true
fi
docker image rm brewbase-sim:lab >/dev/null 2>&1 || true
rm -rf "$LAB_DIR"
echo "Cleaned up."
