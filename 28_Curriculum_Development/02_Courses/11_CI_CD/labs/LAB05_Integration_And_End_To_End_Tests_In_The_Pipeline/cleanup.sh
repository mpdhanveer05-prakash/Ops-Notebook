#!/usr/bin/env bash
# C11-LAB05 cleanup: stop any stack the lab started and remove the folder.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab05}"
if [ -f "$LAB_DIR/brewbase/compose.yaml" ] && command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  (cd "$LAB_DIR/brewbase" && docker compose down -v --remove-orphans >/dev/null 2>&1) || true
fi
rm -rf "$LAB_DIR"
rm -f /tmp/c11-lab05-*
echo "cleanup: done"
