#!/usr/bin/env bash
# C12-LAB12 setup: prepares the working folder (seed file, a config directory with restrictive permissions).
# Needs Docker Engine on Linux. Not run on the authoring machine (no Docker there).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c12-lab12}"
docker rm -f c12l12-db >/dev/null 2>&1 || true
docker volume rm c12l12-pgdata >/dev/null 2>&1 || true
rm -rf "$LAB_DIR"
mkdir -p "$LAB_DIR/config" "$LAB_DIR/backup"
cp "$HERE/files/seed.sql" "$LAB_DIR/seed.sql"
cp "$HERE/files/app.conf" "$LAB_DIR/config/app.conf"
# Part B fault: only the owner of the directory and file may read them.
chmod 700 "$LAB_DIR/config"
chmod 600 "$LAB_DIR/config/app.conf"
echo "Working folder ready: $LAB_DIR (nothing is running yet)."
