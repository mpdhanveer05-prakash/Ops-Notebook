#!/usr/bin/env bash
# C15-LAB32 cleanup: stop the local controller, delete the kind cluster and the working directory.
set -uo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
WORK="$LAB_DIR/.work"
if [ -f "$WORK/controller.pid" ]; then
  pid="$(cat "$WORK/controller.pid")"
  # make run starts go run, which starts the manager: stop the whole process group when possible
  kill -- "-$pid" 2>/dev/null || kill "$pid" 2>/dev/null || true
fi
pkill -f "brewbase-operator" 2>/dev/null || true
kind delete cluster --name c15-operator 2>/dev/null || true
rm -rf "$WORK"
echo "Cleanup complete."
