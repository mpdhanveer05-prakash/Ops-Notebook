#!/usr/bin/env bash
# C15-LAB30 cleanup: delete the kind cluster and everything under .work (clone, age key, downloaded tools).
set -uo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
kind delete cluster --name c15-flux 2>/dev/null || true
rm -rf "$LAB_DIR/.work"
echo "Cleanup complete."
