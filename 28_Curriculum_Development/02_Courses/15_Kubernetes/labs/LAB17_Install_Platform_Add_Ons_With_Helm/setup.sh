#!/usr/bin/env bash
# C15-LAB17 setup: a single-node kind cluster, Helm 4 and the values files.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab17
LAB_DIR="${LAB_DIR:-$HOME/c15-lab17}"
mkdir -p "$LAB_DIR"
cp "$HERE"/files/*.yaml "$LAB_DIR/"
[ -f "$LAB_DIR/predictions.txt" ] || cp "$HERE/files/predictions.txt" "$LAB_DIR/predictions.txt"
ensure_tools
helm version --short
make_cluster "$CLUSTER"
kubectl --context "kind-$CLUSTER" get nodes
echo "Setup done. Files are in $LAB_DIR. Fill in predictions.txt before you run helm template."
