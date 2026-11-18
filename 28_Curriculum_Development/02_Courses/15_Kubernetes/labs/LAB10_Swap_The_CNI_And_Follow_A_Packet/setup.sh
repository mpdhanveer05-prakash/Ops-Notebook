#!/usr/bin/env bash
# C15-LAB10 setup: a three-node kind cluster with the default CNI disabled. The nodes stay NotReady on purpose.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab10
LAB_DIR="${LAB_DIR:-$HOME/c15-lab10}"
mkdir -p "$LAB_DIR"
cp "$HERE"/files/*.yaml "$LAB_DIR/"

ensure_tools
make_cluster "$CLUSTER" "$HERE/files/kind-nocni.yaml"

# the API server answers, but no node can become Ready without a CNI
wait_for "the API server" 120 kubectl --context "kind-$CLUSTER" get nodes
READY="$(kubectl --context "kind-$CLUSTER" get nodes --no-headers | awk '$2 == "Ready"' | wc -l | tr -d ' ')"
echo "Nodes Ready: $READY of 3 (expected 0: there is no CNI yet)"
kubectl --context "kind-$CLUSTER" get nodes
echo "Setup done. Work in $LAB_DIR. Next: install a CNI, then follow a packet (see README.md)."
