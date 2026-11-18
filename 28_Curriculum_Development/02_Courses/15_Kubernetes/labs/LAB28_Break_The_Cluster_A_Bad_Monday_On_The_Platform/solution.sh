#!/usr/bin/env bash
# C15-LAB28 reference solution, in priority order: DNS, admission webhook, node, access, Pod Security; then a postmortem draft.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab28}"
kubectl config use-context kind-c15-lab28 >/dev/null
mkdir -p "$LAB_DIR"

say "== 1. DNS: restore the Corefile, bring CoreDNS back"
kubectl apply -f "$HERE/files/coredns-good.yaml"
kubectl -n kube-system scale deploy coredns --replicas=2
kubectl -n kube-system rollout restart deploy/coredns
kubectl -n kube-system rollout status deploy/coredns --timeout=240s || true

say "== 2. admission: remove the webhook whose backend no longer exists (owner decommissioned it)"
kubectl delete validatingwebhookconfiguration policy-check.brewbase.dev --ignore-not-found

say "== 3. node: start the kubelet on worker2"
docker exec c15-lab28-worker2 systemctl start kubelet
retry 36 5 kubectl wait --for=condition=Ready node/c15-lab28-worker2 --timeout=5s

say "== 4. access: restore the CI RoleBinding"
kubectl -n brewbase create rolebinding ci-deployer --role=deployer --serviceaccount=brewbase:ci-deployer --dry-run=client -o yaml | kubectl apply -f -

say "== 5. Pod Security: the node agent namespace must be privileged"
kubectl label --overwrite ns agents pod-security.kubernetes.io/enforce=privileged
kubectl -n agents rollout restart ds/node-agent || true

kubectl -n brewbase rollout status deploy/client --timeout=240s || true
cat > "$LAB_DIR/postmortem.md" <<'PM'
# Postmortem draft: a bad Monday on the platform

## Summary
Five independent faults left the platform unhealthy: cluster DNS was down, a decommissioned admission webhook blocked Pod creation, one node was NotReady, the CI deployer lost its permissions and the privileged node agent could not start. Service was restored in priority order and every fix was verified.

## Impact
Applications could not resolve Service names, new Pods could not be created in the brewbase namespace, capacity was reduced by one node, pipelines could not deploy and node-level monitoring was missing.

## Timeline
09:00 reports arrive. 09:05 scoping: nodes, kube-system and DNS checked first. 09:12 CoreDNS found at zero replicas with a Corefile typo; restored. 09:20 webhook with failurePolicy Fail and a deleted Service found; removed. 09:25 kubelet on worker2 started. 09:30 RoleBinding restored. 09:35 agents namespace relabelled to privileged. 09:40 health checks pass.

## Root causes
DNS: CoreDNS was scaled to zero and its Corefile had a plugin typo. Admission: the webhook configuration outlived its Service and used failurePolicy Fail. Node: the kubelet service on worker2 was stopped. Access: the RoleBinding for ci-deployer was deleted. Pod Security: the agents namespace was labelled restricted but runs a privileged DaemonSet.

## What went well and badly
Well: scoping by layer found the shared faults quickly; changes were made one at a time. Badly: no alert on CoreDNS replicas or node readiness; the webhook had no owner; RoleBindings were not in version control.

## Action items
Alert on CoreDNS availability and NotReady nodes (platform team, this week). Exclude system namespaces and require replicas and an owner for every webhook (security team, two weeks). Keep RBAC in Git with drift detection (platform team, one month). Document namespace Pod Security levels for node agents (platform team, two weeks).
PM
echo "Solution applied. Run check.sh."
