#!/usr/bin/env bash
# C15-LAB26 setup: kind cluster, Helm 4, kube-prometheus-stack (trimmed values) and the stand-in Brewbase services.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
HELM_VERSION="${HELM_VERSION:-v4.3.2}"
CHART_VERSION="${CHART_VERSION:-93.3.1}"

ensure_tools
if ! command -v helm >/dev/null 2>&1; then
  say "Installing Helm ${HELM_VERSION} into ${BIN_DIR}"
  arch=$(uname -m); case "$arch" in x86_64) arch=amd64 ;; aarch64|arm64) arch=arm64 ;; esac
  tmp=$(mktemp -d)
  curl -fsSL "https://get.helm.sh/helm-${HELM_VERSION}-linux-${arch}.tar.gz" | tar -xz -C "$tmp"
  mv "$tmp/linux-${arch}/helm" "$BIN_DIR/helm"; rm -rf "$tmp"
fi
cluster_up c15-lab26 "$HERE/files/kind-config.yaml"

helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update >/dev/null
helm repo update >/dev/null
helm upgrade --install kps prometheus-community/kube-prometheus-stack --version "$CHART_VERSION" \
  --namespace monitoring --create-namespace -f "$HERE/files/values.yaml" --wait --timeout 10m

kubectl apply -f "$HERE/files/stack.yaml"
for d in orders-api inventory-api worker; do kubectl -n brewbase rollout status "deploy/$d" --timeout=240s; done
echo "Setup complete. Prometheus: kubectl -n monitoring port-forward svc/kps-prometheus 9090 ; Grafana (admin / lab-only-not-a-secret): svc/kps-grafana 3000:80"
