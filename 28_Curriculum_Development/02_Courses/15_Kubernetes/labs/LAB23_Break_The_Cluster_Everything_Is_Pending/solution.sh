#!/usr/bin/env bash
# C15-LAB23 reference solution.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
kubectl config use-context kind-c15-lab23 >/dev/null

say "== fault 1: remove the stale maintenance taint (unblocks zone-b for web and the zone spread)"
kubectl taint node c15-lab23-worker3 maintenance=true:NoSchedule- || true
say "== faults 2 to 5: spread instead of required anti-affinity, sane CPU request, no conflicting zone selector, quota-friendly request"
kubectl apply -f "$HERE/files/fixed.yaml"
for ns_d in brewbase/web brewbase/orders-api brewbase/inventory-api brewbase/inventory-db brewbase-batch/worker; do
  kubectl -n "${ns_d%/*}" rollout status "deploy/${ns_d#*/}" --timeout=240s
done
echo "Solution applied. Run check.sh."
