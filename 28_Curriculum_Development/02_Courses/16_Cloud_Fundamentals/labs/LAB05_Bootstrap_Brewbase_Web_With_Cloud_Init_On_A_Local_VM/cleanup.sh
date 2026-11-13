#!/usr/bin/env bash
# C16-LAB05 cleanup: removes the working folder and, if present, the Multipass VM from the live step.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab05}"
if command -v multipass >/dev/null 2>&1; then
  multipass delete brewbase-web --purge 2>/dev/null || true
fi
rm -rf "$LAB_DIR"
echo "Removed $LAB_DIR (and the brewbase-web VM if it existed)"
