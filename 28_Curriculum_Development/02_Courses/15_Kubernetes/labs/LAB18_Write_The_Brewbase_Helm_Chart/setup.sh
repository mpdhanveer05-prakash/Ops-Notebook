#!/usr/bin/env bash
# C15-LAB18 setup: kind cluster, local OCI registry on localhost:5001, namespaces with the database Secret, values files.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab18
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab18}"
mkdir -p "$LAB_DIR"
cp "$HERE"/files/values-dev.yaml "$HERE"/files/values-prod.yaml "$HERE"/files/ct.yaml "$LAB_DIR/"
ensure_tools
make_cluster "$CLUSTER"

if ! docker ps -a --format '{{.Names}}' | grep -qx c15-lab18-registry; then
  docker run -d --name c15-lab18-registry -p 127.0.0.1:5001:5000 registry:2 >/dev/null
else
  docker start c15-lab18-registry >/dev/null 2>&1 || true
fi
wait_for "the registry" 60 curl -fsS http://localhost:5001/v2/

for ns in brewbase-dev brewbase-prod; do
  kubectl --context "$CTX" create namespace "$ns" --dry-run=client -o yaml | kubectl --context "$CTX" apply -f - >/dev/null
  # lab-only value; real credentials never go into a lab script or a chart
  kubectl --context "$CTX" -n "$ns" create secret generic brewbase-db --from-literal=password=labonly --dry-run=client -o yaml | kubectl --context "$CTX" apply -f - >/dev/null
done
echo "Setup done. Write the chart in $LAB_DIR/brewbase (values-dev.yaml and values-prod.yaml are provided). Registry: localhost:5001 (plain HTTP, lab only)."
