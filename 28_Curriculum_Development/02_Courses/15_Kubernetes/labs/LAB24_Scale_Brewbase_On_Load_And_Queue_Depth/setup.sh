#!/usr/bin/env bash
# C15-LAB24 setup: kind cluster, metrics-server, VPA, KEDA and the stand-in Brewbase workloads.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
METRICS_SERVER_VERSION="${METRICS_SERVER_VERSION:-v0.8.0}"
VPA_VERSION="${VPA_VERSION:-1.8.1}"
KEDA_VERSION="${KEDA_VERSION:-2.21.1}"
WORK="${LAB_DIR:-$HOME/c15-lab24}"

need git; need openssl
ensure_tools
mkdir -p "$WORK"
cluster_up c15-lab24 "$HERE/files/kind-config.yaml"

say "== metrics-server $METRICS_SERVER_VERSION (with --kubelet-insecure-tls: kind only)"
kubectl apply -f "https://github.com/kubernetes-sigs/metrics-server/releases/download/${METRICS_SERVER_VERSION}/components.yaml"
if ! kubectl -n kube-system get deploy metrics-server -o jsonpath='{.spec.template.spec.containers[0].args}' | grep -q insecure-tls; then
  kubectl -n kube-system patch deployment metrics-server --type=json \
    -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'
fi
kubectl -n kube-system rollout status deploy/metrics-server --timeout=180s

say "== Vertical Pod Autoscaler $VPA_VERSION"
if ! kubectl get crd verticalpodautoscalers.autoscaling.k8s.io >/dev/null 2>&1; then
  [ -d "$WORK/autoscaler" ] || git clone --depth 1 --branch "vertical-pod-autoscaler-${VPA_VERSION}" https://github.com/kubernetes/autoscaler.git "$WORK/autoscaler"
  (cd "$WORK/autoscaler/vertical-pod-autoscaler" && ./hack/vpa-up.sh)
fi

say "== KEDA $KEDA_VERSION"
kubectl apply --server-side -f "https://github.com/kedacore/keda/releases/download/v${KEDA_VERSION}/keda-${KEDA_VERSION}.yaml"
kubectl -n keda rollout status deploy/keda-operator --timeout=240s
kubectl -n keda rollout status deploy/keda-operator-metrics-apiserver --timeout=240s

say "== Brewbase stand-ins"
kubectl apply -f "$HERE/files/stack.yaml"
for d in orders-api inventory-api rabbitmq worker; do kubectl -n brewbase rollout status "deploy/$d" --timeout=300s; done
echo "Setup complete. Context: kind-c15-lab24. No autoscaler objects exist yet; that is your job."
