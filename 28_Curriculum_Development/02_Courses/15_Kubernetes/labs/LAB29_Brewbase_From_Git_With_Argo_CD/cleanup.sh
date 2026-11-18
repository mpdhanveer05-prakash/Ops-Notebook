#!/usr/bin/env bash
# C15-LAB29 cleanup: delete the kind cluster and the local working copy.
set -uo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
kind delete cluster --name c15-gitops 2>/dev/null || true
rm -rf "$LAB_DIR/.work"
echo "Cleanup complete."
