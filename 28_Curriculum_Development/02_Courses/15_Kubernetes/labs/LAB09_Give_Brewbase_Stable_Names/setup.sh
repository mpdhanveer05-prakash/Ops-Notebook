#!/usr/bin/env bash
# C15-LAB09 setup: installs pinned kind and kubectl, copies the starter files.
# It does NOT create the cluster or install cloud-provider-kind.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab09}"
CLUSTER="${CLUSTER:-c15-lab09}"

ensure_tools

mkdir -p "$WORK_DIR/brewbase"
cp "$HERE/files/kind-config.yaml"       "$WORK_DIR/kind-config.yaml"
cp "$HERE/files/brewbase/"*             "$WORK_DIR/brewbase/" 2>/dev/null || true
cp "$HERE/files/postgres-headless.yaml" "$WORK_DIR/postgres-headless.yaml"
cp "$HERE/files/web-lb.yaml"            "$WORK_DIR/web-lb.yaml"

say "Starter files are in $WORK_DIR."
say ""
say "Next steps:"
say "  1. kind create cluster --config $WORK_DIR/kind-config.yaml"
say "  2. In a separate terminal: cloud-provider-kind"
say "     Install it first if needed:"
say "     go install sigs.k8s.io/cloud-provider-kind@latest"
say "  3. kubectl apply -f $WORK_DIR/brewbase/"
say "  4. Follow the lab README to create Services and inspect routing."
