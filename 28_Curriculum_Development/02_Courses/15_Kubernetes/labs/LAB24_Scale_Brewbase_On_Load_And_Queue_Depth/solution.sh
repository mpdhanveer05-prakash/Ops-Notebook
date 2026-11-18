#!/usr/bin/env bash
# C15-LAB24 reference solution: HPA with load test, VPA in Off mode, KEDA worker scaled from zero on queue depth.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
source "$HERE/files/mq.sh"
kubectl config use-context kind-c15-lab24 >/dev/null
N=brewbase
replicas() { kubectl -n "$N" get deploy "$1" -o jsonpath='{.status.replicas}'; }
at_least() { [ "$(replicas "$1")" -ge "$2" ] 2>/dev/null; }
at_most() { [ "$(replicas "$1")" -le "$2" ] 2>/dev/null; }
worker_zero() { [ "$(kubectl -n $N get deploy worker -o jsonpath='{.spec.replicas}')" = "0" ]; }

say "== 1. VPA in recommendation mode"
kubectl apply -f "$HERE/files/vpa.yaml"

say "== 2. HPA on orders-api, then load"
kubectl apply -f "$HERE/files/hpa.yaml"
for i in 1 2 3; do
  kubectl -n "$N" delete pod "load-$i" --ignore-not-found >/dev/null
  kubectl -n "$N" run "load-$i" --image=docker.io/library/busybox:1.36 --restart=Never -- \
    sh -c 'while true; do wget -q -O- http://orders-api >/dev/null; done'
done
retry 48 5 at_least orders-api 2 || { echo "orders-api did not scale out" >&2; exit 1; }
say "scaled out to $(replicas orders-api) replicas; stopping the load"
for i in 1 2 3; do kubectl -n "$N" delete pod "load-$i" --wait=false >/dev/null; done
retry 90 5 at_most orders-api 1 || { echo "orders-api did not scale back in" >&2; exit 1; }
say "scaled back in to $(replicas orders-api)"

say "== 3. KEDA: queue empty, worker at zero; then 30 messages"
mq_declare
kubectl apply -f "$HERE/files/keda.yaml"
retry 36 5 worker_zero || { echo "worker did not scale to zero" >&2; exit 1; }
mq_publish 30
retry 36 5 at_least worker 2 || { echo "worker did not scale up on queue depth" >&2; exit 1; }
say "worker scaled up to $(replicas worker); purging the queue"
mq_purge
retry 60 5 worker_zero || { echo "worker did not return to zero" >&2; exit 1; }
echo "Solution applied. VPA recommendations can take a few minutes; run check.sh (it waits)."
