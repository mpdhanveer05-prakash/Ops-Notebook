#!/usr/bin/env bash
# C12-LAB13 cleanup: stops the stack, deletes its volumes and the working folder.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab13}"
if [ -f "$LAB_DIR/compose.yaml" ]; then
  (cd "$LAB_DIR" && docker compose down -v --remove-orphans) || true
fi
docker image rm brewbase-sim:lab >/dev/null 2>&1 || true
rm -rf "$LAB_DIR"
echo "Cleaned up."
