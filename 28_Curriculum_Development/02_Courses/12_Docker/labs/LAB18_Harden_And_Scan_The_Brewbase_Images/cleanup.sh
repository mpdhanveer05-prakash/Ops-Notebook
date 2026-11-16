#!/usr/bin/env bash
# C12-LAB18 cleanup: stops the stack, removes the lab image and the working folder.
set -uo pipefail

ENGINE="${ENGINE:-docker}"
WORK="${LAB_DIR:-$HOME/c12-lab18}"

if [ -f "$WORK/compose.yaml" ]; then
  (cd "$WORK" && "$ENGINE" compose down -v --remove-orphans >/dev/null 2>&1) || true
fi
"$ENGINE" image rm -f c12lab18/orders-api:local >/dev/null 2>&1 || true
rm -rf "$WORK"
echo "cleanup: done"
