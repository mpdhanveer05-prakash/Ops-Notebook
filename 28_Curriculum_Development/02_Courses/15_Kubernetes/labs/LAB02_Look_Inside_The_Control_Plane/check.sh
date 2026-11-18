#!/usr/bin/env bash
# C15-LAB02 check: prints PASS/FAIL lines; exits non-zero if any check fails.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab02}"
CLUSTER=c15-lab02
CP="${CLUSTER}-control-plane"
FAILED=0

kind get clusters 2>/dev/null | grep -qx "$CLUSTER" && pass "cluster $CLUSTER exists" || { fail "cluster $CLUSTER does not exist"; exit 1; }
kubectl config use-context "kind-$CLUSTER" >/dev/null 2>&1

docker exec "$CP" test -f /etc/kubernetes/manifests/kube-scheduler.yaml \
  && pass "scheduler manifest is back in /etc/kubernetes/manifests" || fail "scheduler manifest is missing from /etc/kubernetes/manifests"

ready=$(kubectl -n kube-system get pods -l component=kube-scheduler -o jsonpath='{.items[*].status.containerStatuses[0].ready}' 2>/dev/null)
[ "$ready" = "true" ] && pass "kube-scheduler pod is Ready" || fail "kube-scheduler pod is not Ready (got '$ready')"

desired=$(kubectl get deploy web -o jsonpath='{.spec.replicas}' 2>/dev/null)
avail=$(kubectl get deploy web -o jsonpath='{.status.availableReplicas}' 2>/dev/null)
[ -n "$desired" ] && [ "${avail:-0}" = "$desired" ] && pass "deployment web has all $desired replicas available" || fail "deployment web: ${avail:-0}/${desired:-?} available"

pend=$(kubectl get pods --field-selector=status.phase=Pending --no-headers 2>/dev/null | wc -l)
[ "$pend" = "0" ] && pass "no Pending pods" || fail "$pend pod(s) still Pending"

if kubectl -n kube-system exec "etcd-${CP}" -- etcdctl --endpoints=https://127.0.0.1:2379 \
     --cacert=/etc/kubernetes/pki/etcd/ca.crt --cert=/etc/kubernetes/pki/etcd/server.crt --key=/etc/kubernetes/pki/etcd/server.key \
     get /registry/deployments/default/web --keys-only 2>/dev/null | grep -q '/registry/deployments/default/web'; then
  pass "etcd holds the key /registry/deployments/default/web"
else
  fail "could not read the Deployment key from etcd"
fi

if [ -f "$WORK_DIR/pending.txt" ] && grep -q 'Pending' "$WORK_DIR/pending.txt" && grep -q '<none>' "$WORK_DIR/pending.txt"; then
  pass "pending.txt shows Pending pods without a node"
else
  fail "pending.txt is missing or does not show Pending pods with NODE <none>"
fi

rows=$(grep -c '^| [0-9]' "$WORK_DIR/trace.md" 2>/dev/null || true)
[ "${rows:-0}" -ge 8 ] && pass "trace.md has $rows numbered rows" || fail "trace.md needs at least 8 numbered rows (found ${rows:-0})"
miss=""
for c in kube-apiserver etcd kube-controller-manager kube-scheduler kubelet containerd; do
  grep -qi "$c" "$WORK_DIR/trace.md" 2>/dev/null || miss="$miss $c"
done
[ -z "$miss" ] && pass "trace.md names all six components" || fail "trace.md does not mention:$miss"

[ "$FAILED" = "0" ] && { echo "All checks passed."; exit 0; } || { echo "Some checks failed."; exit 1; }
