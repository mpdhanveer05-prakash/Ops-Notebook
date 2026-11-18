#!/usr/bin/env bash
# C15-LAB17 reference solution.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab17
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab17}"
MS_VERSION="${MS_VERSION:-3.14.0}"
EG_VERSION="${EG_VERSION:-v1.10.0}"
k() { kubectl --context "$CTX" "$@"; }
h() { helm --kube-context "$CTX" "$@"; }
mkdir -p "$LAB_DIR"
cp "$HERE"/files/*.yaml "$LAB_DIR/"
cd "$LAB_DIR"

echo "== predictions (a.yaml replicas 2, b.yaml replicas 3; later file wins; --set wins over files)"
printf '1=3\n2=2\n3=4\n' >predictions.txt

echo "== metrics-server from a classic repository"
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/ >/dev/null 2>&1 || true
helm repo update >/dev/null
helm show values metrics-server/metrics-server --version "$MS_VERSION" | head -20
h upgrade --install metrics-server metrics-server/metrics-server --version "$MS_VERSION" -n kube-system -f values-base.yaml --wait --timeout 5m
h upgrade metrics-server metrics-server/metrics-server --version "$MS_VERSION" -n kube-system -f values-base.yaml -f values-prod.yaml --wait --timeout 5m
h rollback metrics-server 1 -n kube-system --wait --timeout 5m
h history metrics-server -n kube-system | tee history.txt
h get values metrics-server -n kube-system
h get manifest metrics-server -n kube-system | grep -E '^kind:' | sort | uniq -c
wait_for "metrics to be served" 180 k top nodes
k top nodes

echo "== Envoy Gateway from an OCI registry"
h upgrade --install eg oci://docker.io/envoyproxy/gateway-helm --version "$EG_VERSION" -n envoy-gateway-system --create-namespace --wait --timeout 5m
h list -A
k -n kube-system get secret -l owner=helm
helm pull oci://docker.io/envoyproxy/gateway-helm --version "$EG_VERSION" --untar --untardir "$LAB_DIR/pulled" >/dev/null

echo "== effective values for the three combinations"
for combo in "1:-f a.yaml -f b.yaml" "2:-f b.yaml -f a.yaml" "3:-f a.yaml --set replicas=4"; do
  n="${combo%%:*}"; args="${combo#*:}"
  # shellcheck disable=SC2086
  r="$(helm template ms metrics-server/metrics-server --version "$MS_VERSION" $args | awk '/kind: Deployment/{d=1} d && /replicas:/{print $2; exit}')"
  echo "combination $n -> replicas $r"
done

cat >addons.md <<'EOF'
# Add-ons (reference)
| Add-on | Source | Version | Values | Namespace |
|---|---|---|---|---|
| metrics-server | https://kubernetes-sigs.github.io/metrics-server/ (classic repository) | chart 3.14.0 | values-base.yaml (+ values-prod.yaml) | kube-system |
| Envoy Gateway | oci://docker.io/envoyproxy/gateway-helm (OCI) | v1.10.0 | chart defaults | envoy-gateway-system |

Predictions: 1=3, 2=2, 3=4 (files merge in order, later wins; --set wins over files).
History: revision 1 install, 2 upgrade with values-prod.yaml, 3 rollback to 1.

RabbitMQ Cluster Operator evaluation: maintained by the RabbitMQ team, which publishes a release manifest (cluster-operator.yml) rather than an official chart; Bitnami charts reference images from a changed catalogue (DEP-27); decision: apply the release manifest (pinned version) or wrap it in a small chart of our own; review the RBAC it installs and its image source before use.
EOF
echo "Solution applied. Run ./check.sh"
