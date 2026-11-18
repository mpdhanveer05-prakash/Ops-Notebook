#!/usr/bin/env bash
# Removes the working folder and any container the apply-mode test could have left behind.
set -euo pipefail
WORK="${C13_LAB14_DIR:-$HOME/c13-lab14}"
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  docker rm -f brewbase-web-dev >/dev/null 2>&1 || true
fi
rm -rf "$WORK"
echo "Removed $WORK"
