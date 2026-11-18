#!/usr/bin/env bash
# C15-LAB21 setup: kind cluster plus the unhardened stand-in Brewbase workloads in namespace brewbase.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
ensure_tools
cluster_up c15-lab21 "$HERE/files/kind-config.yaml"
kubectl apply -f "$HERE/files/workloads.yaml"
for d in orders-api inventory-api worker; do
  kubectl -n brewbase rollout status "deploy/$d" --timeout=180s
done
echo "Setup complete. Namespace brewbase runs three root workloads. Context: kind-c15-lab21"
