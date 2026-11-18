#!/usr/bin/env bash
# C15-LAB21 check: enforce=restricted is set, all pods run, the registry policy works, bad pods are rejected.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
kubectl config use-context kind-c15-lab21 >/dev/null 2>&1 || { echo "FAIL cluster kind-c15-lab21 not found; run setup.sh"; exit 1; }

enf=$(kubectl get ns brewbase -o jsonpath='{.metadata.labels.pod-security\.kubernetes\.io/enforce}' 2>/dev/null)
if [ "$enf" = "restricted" ]; then pass "namespace brewbase has enforce=restricted"; else fail "namespace brewbase enforce label is '${enf:-unset}', expected restricted"; fi

for d in orders-api inventory-api worker; do
  want=$(kubectl -n brewbase get deploy "$d" -o jsonpath='{.spec.replicas}' 2>/dev/null)
  have=$(kubectl -n brewbase get deploy "$d" -o jsonpath='{.status.availableReplicas}' 2>/dev/null)
  if [ -n "$want" ] && [ "${have:-0}" = "$want" ]; then pass "$d: $have/$want replicas available"; else fail "$d: ${have:-0}/${want:-?} replicas available"; fi
done

# a restricted dry run must be clean for the namespace (no warnings about existing pods)
out=$(kubectl label --dry-run=server --overwrite namespace brewbase pod-security.kubernetes.io/enforce=restricted 2>&1)
if echo "$out" | grep -qi "violate"; then fail "existing pods still violate restricted: $(echo "$out" | grep -i violate | head -1)"; else pass "no existing pod violates restricted"; fi

expect "ValidatingAdmissionPolicy approved-registries exists" kubectl get validatingadmissionpolicy approved-registries
expect "binding approved-registries-brewbase exists" kubectl get validatingadmissionpolicybinding approved-registries-brewbase

hub=$(kubectl apply --dry-run=server -f "$HERE/files/test-hub-pod.yaml" 2>&1); rc=$?
if [ $rc -ne 0 ] && echo "$hub" | grep -q "approved registry"; then pass "Docker Hub test pod rejected by the policy message"; else fail "Docker Hub test pod was not rejected by the registry policy ($(echo "$hub" | head -1))"; fi

root=$(kubectl apply --dry-run=server -f "$HERE/files/test-root-pod.yaml" 2>&1); rc=$?
if [ $rc -ne 0 ] && echo "$root" | grep -q "PodSecurity"; then pass "root test pod rejected by Pod Security Admission"; else fail "root test pod was not rejected by PodSecurity ($(echo "$root" | head -1))"; fi
finish
