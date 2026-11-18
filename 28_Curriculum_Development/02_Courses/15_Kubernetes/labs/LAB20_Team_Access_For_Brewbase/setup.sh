#!/usr/bin/env bash
# C15-LAB20 setup: kind cluster plus the stand-in Brewbase namespaces, workloads, a Secret and a CRD.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab20}"
CLUSTER=c15-lab20

ensure_tools
mkdir -p "$LAB_DIR"
cluster_up "$CLUSTER" "$HERE/files/kind-config.yaml"
kubectl apply -f "$HERE/files/stack.yaml"
kubectl wait --for=condition=Established crd/brewrecipes.brewbase.dev --timeout=60s
kubectl apply -f "$HERE/files/recipe.yaml"
kubectl -n brewbase-dev rollout status deploy/orders-api --timeout=180s
kubectl -n brewbase-staging rollout status deploy/orders-api --timeout=180s
echo "Lab folder: $LAB_DIR (put certificates and kubeconfigs there)"
echo "Setup complete. Cluster context: kind-$CLUSTER"
