#!/usr/bin/env bash
# C15-LAB22 setup (BROKEN START): kind without its default CNI, Calico, stand-in Brewbase, then the teammate's change.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
CALICO_VERSION="${CALICO_VERSION:-v3.33.1}"

ensure_tools
cluster_up c15-lab22 "$HERE/files/kind-config.yaml" --no-wait
if ! kubectl -n kube-system get ds calico-node >/dev/null 2>&1; then
  say "Installing Calico $CALICO_VERSION (a CNI that enforces NetworkPolicy)"
  kubectl apply -f "https://raw.githubusercontent.com/projectcalico/calico/${CALICO_VERSION}/manifests/calico.yaml"
fi
kubectl -n kube-system rollout status ds/calico-node --timeout=300s
kubectl -n kube-system rollout status deploy/calico-kube-controllers --timeout=300s
kubectl wait --for=condition=Ready node --all --timeout=300s
kubectl -n kube-system rollout status deploy/coredns --timeout=300s

kubectl apply -f "$HERE/files/stack.yaml"
for d in orders-api inventory-api queue worker; do kubectl -n brewbase rollout status "deploy/$d" --timeout=240s; done
kubectl -n monitoring rollout status deploy/scraper --timeout=240s
# let the healthy system log a few good lines first, then apply the teammate's change
sleep 15
kubectl apply -f "$HERE/files/teammate-change.yaml"
echo "Setup complete. The teammate's default-deny policies and tighter worker role are in place. Orders are failing."
echo "Start with: kubectl -n brewbase logs deploy/worker --tail=5"
