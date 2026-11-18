#!/usr/bin/env bash
# C15-LAB16 setup: a kind cluster and the flat Brewbase manifests to convert.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab16
LAB_DIR="${LAB_DIR:-$HOME/c15-lab16}"
mkdir -p "$LAB_DIR"
cp -r "$HERE/files/plain" "$LAB_DIR/"
ensure_tools
make_cluster "$CLUSTER"
kubectl --context "kind-$CLUSTER" get nodes
echo "Setup done. Convert $LAB_DIR/plain/brewbase.yaml into $LAB_DIR/kustomize/ (base, components/pdb, overlays/dev|staging|prod)."
