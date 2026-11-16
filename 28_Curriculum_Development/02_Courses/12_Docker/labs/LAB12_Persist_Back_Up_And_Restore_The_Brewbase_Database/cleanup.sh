#!/usr/bin/env bash
# C12-LAB12 cleanup: removes the container, the volume and the working folder.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab12}"
docker rm -f c12l12-db >/dev/null 2>&1 || true
docker volume rm c12l12-pgdata >/dev/null 2>&1 || true
rm -rf "$LAB_DIR"
echo "Cleaned up."
