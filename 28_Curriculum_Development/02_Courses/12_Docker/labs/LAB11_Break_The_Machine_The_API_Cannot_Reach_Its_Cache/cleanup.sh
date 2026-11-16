#!/usr/bin/env bash
# C12-LAB11 cleanup: removes the containers, the network and the working folder.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab11}"
docker rm -f c12l11-api c12l11-cache >/dev/null 2>&1 || true
docker network rm c12l11-back >/dev/null 2>&1 || true
rm -rf "$LAB_DIR"
echo "Cleaned up."
