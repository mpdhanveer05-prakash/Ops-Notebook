#!/usr/bin/env bash
# C15-LAB14 setup: a single-node kind cluster and the lab manifests in ~/c15-lab14.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab14
LAB_DIR="${LAB_DIR:-$HOME/c15-lab14}"
mkdir -p "$LAB_DIR"
cp "$HERE"/files/*.yaml "$LAB_DIR/"
ensure_tools
make_cluster "$CLUSTER"
kubectl --context "kind-$CLUSTER" get nodes
echo "Setup done. Manifests are in $LAB_DIR (context kind-$CLUSTER)."
