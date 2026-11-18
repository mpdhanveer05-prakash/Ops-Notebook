#!/usr/bin/env bash
# C15-LAB31 setup: kind cluster with Envoy Gateway, Argo Rollouts (+ Gateway API plugin), a minimal Prometheus,
# a baseline orders-api Deployment (v1) behind a Gateway and HTTPRoute, and a load generator.
set -euo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
CLUSTER=c15-rollouts
NODE_IMAGE="kindest/node:v1.37.0"
EG_VERSION=v1.10.0
ROLLOUTS_VERSION=v1.10.2

for c in docker kind kubectl; do
  command -v "$c" >/dev/null || { echo "missing required tool: $c" >&2; exit 1; }
done

if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
  echo "kind cluster $CLUSTER already exists"
else
  kind create cluster --name "$CLUSTER" --image "$NODE_IMAGE" --wait 120s
fi
kubectl config use-context "kind-$CLUSTER" >/dev/null

# Envoy Gateway (includes the Gateway API CRDs)
kubectl apply --server-side --force-conflicts -f "https://github.com/envoyproxy/gateway/releases/download/${EG_VERSION}/install.yaml"
kubectl -n envoy-gateway-system wait deployment/envoy-gateway --for=condition=Available --timeout=300s
kubectl apply -f "$LAB_DIR/files/base/gateway.yaml"

# Argo Rollouts controller and the Gateway API traffic-router plugin
kubectl create namespace argo-rollouts --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -n argo-rollouts -f "https://github.com/argoproj/argo-rollouts/releases/download/${ROLLOUTS_VERSION}/install.yaml"
kubectl -n argo-rollouts rollout status deployment/argo-rollouts --timeout=300s
kubectl apply --server-side --force-conflicts -f "$LAB_DIR/files/base/rollouts-plugin.yaml"
kubectl -n argo-rollouts rollout restart deployment/argo-rollouts
kubectl -n argo-rollouts rollout status deployment/argo-rollouts --timeout=300s

# Prometheus and the application
kubectl apply -f "$LAB_DIR/files/base/prometheus.yaml"
kubectl -n brewbase create configmap orders-api-code --from-file=orders_api.py="$LAB_DIR/files/orders_api.py" \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f "$LAB_DIR/files/base/orders-api.yaml"
kubectl -n monitoring rollout status deployment/prometheus --timeout=300s
kubectl -n brewbase rollout status deployment/orders-api --timeout=300s

# Load generator aimed at the Envoy proxy Service that Envoy Gateway created for our Gateway
SVC=""
for _ in $(seq 1 60); do
  SVC="$(kubectl -n envoy-gateway-system get svc \
    -l gateway.envoyproxy.io/owner-gateway-name=brewbase-gw,gateway.envoyproxy.io/owner-gateway-namespace=brewbase \
    -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)"
  [ -n "$SVC" ] && break
  sleep 3
done
[ -n "$SVC" ] || { echo "Envoy proxy Service for the Gateway was not created" >&2; exit 1; }
kubectl -n envoy-gateway-system wait deployment \
  -l gateway.envoyproxy.io/owner-gateway-name=brewbase-gw --for=condition=Available --timeout=300s
sed "s#__GATEWAY_HOST__#${SVC}.envoy-gateway-system.svc.cluster.local#" "$LAB_DIR/files/base/loadgen.yaml" | kubectl apply -f -
kubectl -n brewbase rollout status deployment/loadgen --timeout=120s
echo "Setup complete: orders-api v1 runs as a Deployment behind Envoy Gateway; Prometheus is scraping it."
