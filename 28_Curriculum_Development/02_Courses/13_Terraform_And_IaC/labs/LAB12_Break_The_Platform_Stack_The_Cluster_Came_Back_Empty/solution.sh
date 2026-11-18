#!/usr/bin/env bash
# Reference fix: split into a cluster layer and a platform layer, restore the add-ons, hand Brewbase to a GitOps stand-in.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="${C13_LAB12_DIR:-$HOME/c13-lab12}"
IAC="${IAC:-$(command -v terraform || command -v tofu)}"
[ -d "$WORK/single" ] || bash "$HERE/setup.sh"
cd "$WORK/single"
# The in-cluster resources disappear with the old cluster: stop tracking them before the cluster layer replaces it.
"$IAC" state rm helm_release.addon_echo kubernetes_namespace_v1.platform || true
mkdir -p "$WORK/cluster" "$WORK/platform"
cp "$HERE/files/solution/cluster/main.tf" "$WORK/cluster/main.tf"
cp "$HERE/files/solution/platform/main.tf" "$WORK/platform/main.tf"
# Retire the old cluster and its single-stack state.
"$IAC" destroy -input=false -auto-approve -target=kind_cluster.this || kind delete cluster --name c13lab12
cd "$WORK/cluster"
"$IAC" init -input=false
"$IAC" apply -input=false -auto-approve
cd "$WORK/platform"
"$IAC" init -input=false
"$IAC" apply -input=false -auto-approve
kubectl --kubeconfig "$WORK/cluster/kubeconfig" apply -f "$WORK/gitops/brewbase-web.yaml"
kubectl --kubeconfig "$WORK/cluster/kubeconfig" -n brewbase rollout status deploy/brewbase-web --timeout=180s
