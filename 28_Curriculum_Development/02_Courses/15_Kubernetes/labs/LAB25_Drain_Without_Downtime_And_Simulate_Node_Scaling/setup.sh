#!/usr/bin/env bash
# C15-LAB25 setup: four-node kind cluster, stand-in Brewbase, the request loop, and KWOK (controller only).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
KWOK_VERSION="${KWOK_VERSION:-v0.8.0}"
ensure_tools
cluster_up c15-lab25 "$HERE/files/kind-config.yaml"
kubectl apply -f "$HERE/files/stack.yaml"
for d in orders-api inventory-api; do kubectl -n brewbase rollout status "deploy/$d" --timeout=240s; done
kubectl -n brewbase wait --for=condition=Ready pod/loadgen --timeout=180s
say "== KWOK $KWOK_VERSION"
kubectl apply -f "https://github.com/kubernetes-sigs/kwok/releases/download/${KWOK_VERSION}/kwok.yaml"
kubectl apply -f "https://github.com/kubernetes-sigs/kwok/releases/download/${KWOK_VERSION}/stage-fast.yaml"
kubectl -n kube-system rollout status deploy/kwok-controller --timeout=180s
echo "Setup complete. Try: kubectl drain c15-lab25-worker --ignore-daemonsets --delete-emptydir-data --timeout=60s (it will hang on inventory-api)."
