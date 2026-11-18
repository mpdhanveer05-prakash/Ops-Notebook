#!/usr/bin/env bash
# C15-LAB13 setup: a single-node kind cluster with kind's default local-path StorageClass.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab13
LAB_DIR="${LAB_DIR:-$HOME/c15-lab13}"
mkdir -p "$LAB_DIR"
cp "$HERE"/files/*.yaml "$LAB_DIR/"
ensure_tools
make_cluster "$CLUSTER"
kubectl --context "kind-$CLUSTER" get storageclass
echo "Setup done. Work in $LAB_DIR (kubectl context kind-$CLUSTER)."
