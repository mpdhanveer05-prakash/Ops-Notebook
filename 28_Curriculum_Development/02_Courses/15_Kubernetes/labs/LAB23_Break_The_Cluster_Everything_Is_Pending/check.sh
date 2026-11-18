#!/usr/bin/env bash
# C15-LAB23 check: every Deployment available, APIs spread over at least two zones with spread constraints.
# Must FAIL after setup.sh and PASS after the fixes (or solution.sh).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
kubectl config use-context kind-c15-lab23 >/dev/null 2>&1 || { echo "FAIL cluster kind-c15-lab23 not found; run setup.sh"; exit 1; }

avail() { # ns deploy -> true when availableReplicas == spec.replicas
  local want have
  want=$(kubectl -n "$1" get deploy "$2" -o jsonpath='{.spec.replicas}' 2>/dev/null)
  have=$(kubectl -n "$1" get deploy "$2" -o jsonpath='{.status.availableReplicas}' 2>/dev/null)
  [ -n "$want" ] && [ "${have:-0}" = "$want" ]
}
for t in brewbase/web brewbase/orders-api brewbase/inventory-api brewbase/inventory-db brewbase-batch/worker; do
  ns=${t%/*}; d=${t#*/}
  if retry 12 5 avail "$ns" "$d"; then pass "$ns/$d: all replicas available"
  else fail "$ns/$d: $(kubectl -n "$ns" get deploy "$d" -o jsonpath='{.status.availableReplicas}' 2>/dev/null)/$(kubectl -n "$ns" get deploy "$d" -o jsonpath='{.spec.replicas}' 2>/dev/null) available"; fi
done

zones_of() { # deployment label app=$1 -> distinct zones of running pods
  local n z
  for n in $(kubectl -n brewbase get pods -l "app=$1" --field-selector=status.phase=Running -o jsonpath='{.items[*].spec.nodeName}' 2>/dev/null); do
    kubectl get node "$n" -o jsonpath='{.metadata.labels.topology\.kubernetes\.io/zone}{"\n"}' 2>/dev/null
  done | sort -u | grep -c .
}
for a in orders-api inventory-api; do
  z=$(zones_of "$a")
  if [ "${z:-0}" -ge 2 ]; then pass "$a runs in $z zones"; else fail "$a runs in ${z:-0} zone(s); expected at least 2"; fi
  tk=$(kubectl -n brewbase get deploy "$a" -o jsonpath='{.spec.template.spec.topologySpreadConstraints[*].topologyKey}' 2>/dev/null)
  if echo "$tk" | grep -q "topology.kubernetes.io/zone"; then pass "$a has a zone topologySpreadConstraint"; else fail "$a has no zone topologySpreadConstraint"; fi
done
pending=$(kubectl get pods -A --field-selector=status.phase=Pending --no-headers 2>/dev/null | grep -c .)
if [ "${pending:-0}" -eq 0 ]; then pass "no Pending pods in the cluster"; else fail "$pending Pending pod(s) remain"; fi
finish
