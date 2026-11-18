#!/usr/bin/env bash
# C15-LAB11 reference solution.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab11
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab11}"
EG_VERSION="${EG_VERSION:-v1.10.0}"
CM_VERSION="${CM_VERSION:-v1.21.3}"
k() { kubectl --context "$CTX" "$@"; }
mkdir -p "$LAB_DIR"
cp "$HERE"/files/*.yaml "$LAB_DIR/"

echo "== Envoy Gateway $EG_VERSION"
helm upgrade --install eg oci://docker.io/envoyproxy/gateway-helm --version "$EG_VERSION" \
  --kube-context "$CTX" -n envoy-gateway-system --create-namespace
k wait --timeout=5m -n envoy-gateway-system deployment/envoy-gateway --for=condition=Available

echo "== cert-manager $CM_VERSION"
k apply -f "https://github.com/cert-manager/cert-manager/releases/download/${CM_VERSION}/cert-manager.yaml"
k -n cert-manager rollout status deployment/cert-manager-webhook --timeout=240s
k -n cert-manager rollout status deployment/cert-manager --timeout=240s

echo "== applications, then platform resources, then routes"
k apply -f "$LAB_DIR/apps.yaml"
# the webhook can need a few more seconds before it accepts issuers
wait_for "cert-manager to accept the issuer" 120 k apply -f "$LAB_DIR/platform.yaml"
k apply -f "$LAB_DIR/platform.yaml"
k apply -f "$LAB_DIR/routes.yaml"
k -n infra wait certificate/brewbase-tls --for=condition=Ready --timeout=120s
k -n infra wait gateway/brewbase-gw --for=condition=Programmed --timeout=300s
for ns in brewbase brewbase-canary; do k -n "$ns" wait deployment --all --for=condition=Available --timeout=180s; done
k -n brewbase wait httproute/brewbase --for=condition=Accepted --timeout=120s

echo "== ingress2gateway"
ingress2gateway print --providers=ingress-nginx --input-file "$LAB_DIR/legacy-ingress.yaml" >"$LAB_DIR/converted.yaml" 2>"$LAB_DIR/converted-warnings.txt" || true
cat "$LAB_DIR/converted-warnings.txt" || true
grep -c "kind: HTTPRoute" "$LAB_DIR/converted.yaml" || true

cat >"$LAB_DIR/migration-notes.md" <<'EOF'
# Migration notes (reference)
- ssl-redirect, proxy-body-size and configuration-snippet are controller-specific annotations; see converted-warnings.txt for what the tool could not translate.
- The generated Gateway class name must be changed to `eg`; the TLS secret must live with the Gateway owner.
- Verify with curl --resolve against the new Gateway before switching DNS.
EOF
echo "Solution applied. Run ./check.sh"
