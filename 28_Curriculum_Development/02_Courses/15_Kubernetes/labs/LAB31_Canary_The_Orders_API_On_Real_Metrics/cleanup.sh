#!/usr/bin/env bash
# C15-LAB31 cleanup: delete the kind cluster.
set -uo pipefail
kind delete cluster --name c15-rollouts 2>/dev/null || true
echo "Cleanup complete."
