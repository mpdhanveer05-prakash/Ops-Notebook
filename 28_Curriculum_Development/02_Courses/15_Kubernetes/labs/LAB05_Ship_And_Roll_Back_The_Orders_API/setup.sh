#!/usr/bin/env bash
# C15-LAB05 setup: pinned tools, a two-node kind cluster, namespace lab05, and the starting files.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab05}"
CLUSTER=c15-lab05
ensure_tools
mkdir -p "$WORK_DIR"
create_cluster "$CLUSTER" "$HERE/files/kind-config.yaml"
kubectl create namespace lab05 --dry-run=client -o yaml | kubectl apply -f -
cp "$HERE/files/orders-api.yaml" "$HERE/files/loadloop.yaml" "$WORK_DIR/"
say "Ready. Files in $WORK_DIR: orders-api.yaml (v1) and loadloop.yaml. Deploy v1, start the loop, then roll out v2 (nginx:1.30.6-alpine) and a broken v3."
