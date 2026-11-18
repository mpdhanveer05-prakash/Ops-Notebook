#!/usr/bin/env bash
# C15-LAB01 setup: installs pinned kind and kubectl if missing and copies the starter files.
# It does NOT create the cluster: writing and using the kind config is the exercise.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab01}"
ensure_tools
mkdir -p "$WORK_DIR"
cp "$HERE/files/kind-config.yaml" "$WORK_DIR/kind-config.yaml"
cp "$HERE/files/web.yaml" "$WORK_DIR/web.yaml"
say "Starter files are in $WORK_DIR (kind-config.yaml, web.yaml)."
say "Next: kind create cluster --config $WORK_DIR/kind-config.yaml"
