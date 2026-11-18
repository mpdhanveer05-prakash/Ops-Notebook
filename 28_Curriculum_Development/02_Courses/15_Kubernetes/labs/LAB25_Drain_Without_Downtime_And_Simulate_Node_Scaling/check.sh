#!/usr/bin/env bash
# C15-LAB25 check: PDBs and spread exist, no node left cordoned, failure ratio under 1 percent, KWOK demo placed.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
kubectl config use-context kind-c15-lab25 >/dev/null 2>&1 || { echo "FAIL cluster kind-c15-lab25 not found; run setup.sh"; exit 1; }
N=brewbase

pdb_max=$(kubectl -n $N get pdb orders-api -o jsonpath='{.spec.maxUnavailable}' 2>/dev/null)
pdb_min=$(kubectl -n $N get pdb orders-api -o jsonpath='{.spec.minAvailable}' 2>/dev/null)
if [ -n "$pdb_max$pdb_min" ]; then pass "PDB orders-api exists (maxUnavailable='$pdb_max' minAvailable='$pdb_min')"; else fail "no PDB for orders-api"; fi

inv=$(kubectl -n $N get deploy inventory-api -o jsonpath='{.spec.replicas}' 2>/dev/null)
allowed=$(kubectl -n $N get pdb inventory-api -o jsonpath='{.status.disruptionsAllowed}' 2>/dev/null)
if [ "${inv:-0}" -ge 2 ] && [ "${allowed:-0}" -ge 1 ]; then pass "inventory-api has $inv replicas and its PDB allows $allowed disruption(s)"; else fail "inventory-api would still block a drain (replicas=${inv:-?}, allowed disruptions=${allowed:-?})"; fi

tk=$(kubectl -n $N get deploy orders-api -o jsonpath='{.spec.template.spec.topologySpreadConstraints[*].topologyKey}' 2>/dev/null)
if echo "$tk" | grep -q "kubernetes.io/hostname"; then pass "orders-api has a hostname spread constraint"; else fail "orders-api has no hostname spread constraint"; fi

cordoned=$(kubectl get nodes -o jsonpath='{range .items[?(@.spec.unschedulable==true)]}{.metadata.name}{" "}{end}' 2>/dev/null)
if [ -z "$cordoned" ]; then pass "no node is left cordoned"; else fail "cordoned nodes remain: $cordoned (kubectl uncordon)"; fi

line=$(kubectl -n $N logs pod/loadgen --tail=1 2>/dev/null)
ok=$(echo "$line" | sed -n 's/.*ok=\([0-9]*\).*/\1/p'); bad=$(echo "$line" | sed -n 's/.*fail=\([0-9]*\).*/\1/p')
if [ -n "$ok" ] && [ -n "$bad" ] && [ $((bad * 100)) -lt $((ok + bad)) ]; then pass "request loop: ok=$ok fail=$bad (under 1 percent failures)"
else fail "request loop result '$line' is missing or shows 1 percent or more failures"; fi

kw=$(kubectl get nodes -l type=kwok --no-headers 2>/dev/null | grep -c .)
if [ "${kw:-0}" -ge 4 ]; then pass "$kw KWOK fake nodes exist"; else fail "expected 4 KWOK nodes, found ${kw:-0}"; fi
run=$(kubectl -n kwok-demo get pods --field-selector=status.phase=Running --no-headers 2>/dev/null | grep -c .)
if [ "${run:-0}" -eq 30 ]; then pass "all 30 burst Pods are Running on fake nodes"; else fail "$run of 30 burst Pods are Running"; fi
finish
