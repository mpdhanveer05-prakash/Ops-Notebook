#!/usr/bin/env bash
# C15-LAB12 setup: builds a Gateway + stand-in Brewbase stack and injects five faults. Do not read the manifests before you try.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab12
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab12}"
EG_VERSION="${EG_VERSION:-v1.10.0}"
CM_VERSION="${CM_VERSION:-v1.21.3}"
k() { kubectl --context "$CTX" "$@"; }
mkdir -p "$LAB_DIR"

ensure_tools
make_cluster "$CLUSTER"

helm upgrade --install eg oci://docker.io/envoyproxy/gateway-helm --version "$EG_VERSION" \
  --kube-context "$CTX" -n envoy-gateway-system --create-namespace >/dev/null
k wait --timeout=5m -n envoy-gateway-system deployment/envoy-gateway --for=condition=Available
k apply -f "https://github.com/cert-manager/cert-manager/releases/download/${CM_VERSION}/cert-manager.yaml" >/dev/null
k -n cert-manager rollout status deployment/cert-manager-webhook --timeout=240s
k -n cert-manager rollout status deployment/cert-manager --timeout=240s

DNS_IP="$(k -n kube-system get svc kube-dns -o jsonpath='{.spec.clusterIP}')"
sed "s/@@DNS_IP@@/$DNS_IP/" "$HERE/files/apps.yaml" | k apply -f - >/dev/null
wait_for "cert-manager to accept the issuer" 120 k apply -f "$HERE/files/platform.yaml"
k apply -f "$HERE/files/platform.yaml" >/dev/null
k apply -f "$HERE/files/routes.yaml" >/dev/null
k -n infra wait gateway/brewbase-gw --for=condition=Programmed --timeout=300s
for ns in brewbase brewbase-orders; do k -n "$ns" wait deployment --all --for=condition=Available --timeout=240s; done

# fault 5: a typo in the CoreDNS cluster domain, applied last
COREFILE="$(k -n kube-system get configmap coredns -o jsonpath='{.data.Corefile}')"
echo "$COREFILE" | sed 's/kubernetes cluster\.local/kubernetes cluster.locl/' >"$LAB_DIR/.corefile.tmp"
if cmp -s <(echo "$COREFILE") "$LAB_DIR/.corefile.tmp"; then echo "WARNING: the Corefile did not change; fault 5 was not injected"; fi
k -n kube-system create configmap coredns --from-file=Corefile="$LAB_DIR/.corefile.tmp" --dry-run=client -o yaml | k apply -f - >/dev/null
rm -f "$LAB_DIR/.corefile.tmp"
k -n kube-system rollout restart deployment/coredns >/dev/null
k -n kube-system rollout status deployment/coredns --timeout=120s >/dev/null

cat <<'EOF'

The Brewbase staging stack is up on kind cluster c15-lab12 (context kind-c15-lab12).
Symptoms reported by users:
  https://brewbase.localtest.me/              -> 503
  https://brewbase.localtest.me/api/inventory -> 503
  https://brewbase.localtest.me/api/orders    -> 404
Reach the Gateway with:  kubectl --context kind-c15-lab12 -n envoy-gateway-system port-forward svc/<envoy service> 18443:443
and curl --resolve brewbase.localtest.me:18443:127.0.0.1 (CA in secret infra/brewbase-tls, key ca.crt).
Restore end-to-end traffic and write ~/c15-lab12/incident.md (Symptom, Timeline, Causes, Fix, Prevention).
EOF
