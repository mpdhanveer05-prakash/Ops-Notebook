#!/usr/bin/env bash
# C12-LAB14 cleanup: stops every stack variant, removes volumes, the image and the working folder.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab14}"
if [ -d "$LAB_DIR" ]; then
  (
    cd "$LAB_DIR" || exit 0
    docker compose down -v --remove-orphans
    if [ -f compose.ci.yaml ]; then docker compose -f compose.yaml -f compose.ci.yaml down -v --remove-orphans; fi
  ) >/dev/null 2>&1 || true
fi
docker image rm brewbase-sim:lab >/dev/null 2>&1 || true
rm -rf "$LAB_DIR"
echo "Cleaned up."
