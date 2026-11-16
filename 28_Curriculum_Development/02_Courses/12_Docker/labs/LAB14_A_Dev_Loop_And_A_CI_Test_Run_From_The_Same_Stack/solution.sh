#!/usr/bin/env bash
# C12-LAB14 reference solution: installs the three reference files and starts the dev stack.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c12-lab14}"
[ -d "$LAB_DIR/sim" ] || { echo "run setup.sh first"; exit 1; }
cp "$HERE/files/solution_compose.yaml" "$LAB_DIR/compose.yaml"
cp "$HERE/files/solution_override.yaml" "$LAB_DIR/compose.override.yaml"
cp "$HERE/files/solution_ci.yaml" "$LAB_DIR/compose.ci.yaml"
cd "$LAB_DIR"
docker compose down -v --remove-orphans >/dev/null 2>&1 || true   # an old volume would hold the old database password
docker compose config -q
docker compose up -d --build
docker compose ps
