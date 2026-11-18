#!/usr/bin/env bash
# C11-LAB04 cleanup: remove the local folder and the local test image.
set -euo pipefail
rm -rf "${LAB_DIR:-$HOME/c11-lab04}"
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then docker rmi -f c11-lab04-orders-api:check >/dev/null 2>&1 || true; fi
rm -f /tmp/c11-lab04-*
echo "cleanup: done (delete the GHCR package and the repository yourself if you created them)"
