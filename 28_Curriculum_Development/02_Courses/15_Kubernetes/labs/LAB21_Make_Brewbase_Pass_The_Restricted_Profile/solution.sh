#!/usr/bin/env bash
# C15-LAB21 reference solution: warn first, harden, preview, enforce, then add the registry policy.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
kubectl config use-context kind-c15-lab21 >/dev/null

say "== 1. warn and audit at restricted (nothing is blocked)"
kubectl label --overwrite namespace brewbase \
  pod-security.kubernetes.io/warn=restricted pod-security.kubernetes.io/audit=restricted
say "== 2. re-applying the old manifests shows the warnings"
kubectl apply -f "$HERE/files/workloads.yaml" 2>&1 | grep -i "would violate" || true

say "== 3. apply the hardened manifests"
kubectl apply -f "$HERE/files/hardened.yaml"
for d in orders-api inventory-api worker; do
  kubectl -n brewbase rollout status "deploy/$d" --timeout=180s
done

say "== 4. preview, then enforce restricted (existing root pods are already replaced)"
kubectl label --dry-run=server --overwrite namespace brewbase pod-security.kubernetes.io/enforce=restricted
kubectl label --overwrite namespace brewbase pod-security.kubernetes.io/enforce=restricted \
  pod-security.kubernetes.io/enforce-version=v1.37

say "== 5. registry policy"
kubectl apply -f "$HERE/files/policy.yaml"
# the policy takes a moment to become active; wait until the Docker Hub test pod is rejected
rejected() { ! kubectl apply --dry-run=server -f "$HERE/files/test-hub-pod.yaml"; }
retry 30 2 rejected || { echo "the policy did not become active" >&2; exit 1; }
echo "Solution applied. Run check.sh."
