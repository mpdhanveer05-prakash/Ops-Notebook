#!/usr/bin/env bash
# C15-LAB25 reference solution: PDBs and spread, rolling drains under load, KWOK fake nodes.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
kubectl config use-context kind-c15-lab25 >/dev/null
ready_all() { # every Deployment in brewbase has all replicas available
  local d want have
  for d in orders-api inventory-api; do
    want=$(kubectl -n brewbase get deploy "$d" -o jsonpath='{.spec.replicas}')
    have=$(kubectl -n brewbase get deploy "$d" -o jsonpath='{.status.availableReplicas}')
    [ "${have:-0}" = "$want" ] || return 1
  done
}

say "== 1. PDBs and spread (inventory-api gets 2 replicas and a PDB that allows one disruption)"
kubectl apply -f "$HERE/files/fixed.yaml"
for d in orders-api inventory-api; do kubectl -n brewbase rollout status "deploy/$d" --timeout=240s; done

say "== 2. drain every worker in turn while the load loop runs"
for n in c15-lab25-worker c15-lab25-worker2 c15-lab25-worker3; do
  say "draining $n"
  kubectl drain "$n" --ignore-daemonsets --delete-emptydir-data --timeout=180s
  retry 60 5 ready_all || { echo "workloads did not recover after draining $n" >&2; exit 1; }
  kubectl uncordon "$n"
  retry 60 5 ready_all
done
kubectl -n brewbase logs pod/loadgen --tail=1

say "== 3. KWOK: three fake 8-CPU nodes and 30 one-CPU Pods"
kubectl apply -f "$HERE/files/kwok-demo.yaml"
running() { [ "$(kubectl -n kwok-demo get pods --field-selector=status.phase=Running --no-headers 2>/dev/null | grep -c .)" -ge "$1" ]; }
retry 60 5 running 24 || { echo "KWOK pods did not reach 24 Running" >&2; exit 1; }
say "Pending after three nodes: $(kubectl -n kwok-demo get pods --field-selector=status.phase=Pending --no-headers | grep -c .)  (an autoscaler would add 1 more 8-CPU node)"
kubectl apply -f "$HERE/files/kwok-node-3.yaml"
retry 60 5 running 30 || { echo "KWOK pods did not reach 30 Running after the fourth node" >&2; exit 1; }
echo "Solution applied. Run check.sh."
