#!/usr/bin/env bash
# C15-LAB01 check: prints PASS/FAIL lines; exits non-zero if any check fails.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
CLUSTER=c15-lab01
FAILED=0
export PATH="$BIN_DIR:$PATH"

kind get clusters 2>/dev/null | grep -qx "$CLUSTER" && pass "cluster $CLUSTER exists" || { fail "cluster $CLUSTER does not exist"; exit 1; }
kubectl config use-context "kind-$CLUSTER" >/dev/null 2>&1

nodes=$(kubectl get nodes --no-headers 2>/dev/null | wc -l)
[ "$nodes" = "3" ] && pass "3 nodes" || fail "expected 3 nodes, found $nodes"
notready=$(kubectl get nodes --no-headers 2>/dev/null | awk '$2 != "Ready"' | wc -l)
[ "$notready" = "0" ] && pass "all nodes Ready" || fail "$notready node(s) not Ready"
workers=$(kubectl get nodes -l '!node-role.kubernetes.io/control-plane' --no-headers 2>/dev/null | wc -l)
[ "$workers" = "2" ] && pass "2 worker nodes" || fail "expected 2 workers, found $workers"

cap=$(kubectl get nodes -o jsonpath='{range .items[*]}{.status.capacity.pods}{"\n"}{end}' 2>/dev/null | sort -u | tr '\n' ' ')
[ "$cap" = "60 " ] && pass "kubeadm patch applied: every node reports maxPods 60" || fail "node pod capacity is '$cap', expected 60"

ready=$(kubectl get deploy web -o jsonpath='{.status.readyReplicas}' 2>/dev/null)
[ "${ready:-0}" = "3" ] && pass "deployment web has 3 ready replicas" || fail "deployment web has ${ready:-0} ready replicas"

onworkers=$(kubectl get pods -l app.kubernetes.io/name=web -o jsonpath='{range .items[*]}{.spec.nodeName}{"\n"}{end}' 2>/dev/null | grep -c -- '-worker')
[ "$onworkers" = "3" ] && pass "all 3 pods run on worker nodes" || fail "only $onworkers pod(s) run on worker nodes"

code=$(curl -s -o /dev/null -m 10 -w '%{http_code}' http://localhost:18080/ 2>/dev/null || true)
[ "$code" = "200" ] && pass "http://localhost:18080/ answers 200 through the NodePort mapping" || fail "http://localhost:18080/ answered '$code'"

[ "$FAILED" = "0" ] && { echo "All checks passed."; exit 0; } || { echo "Some checks failed."; exit 1; }
