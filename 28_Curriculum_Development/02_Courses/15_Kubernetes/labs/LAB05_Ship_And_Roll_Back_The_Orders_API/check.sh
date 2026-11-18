#!/usr/bin/env bash
# C15-LAB05 check: prints PASS/FAIL lines; exits non-zero if any check fails.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
CLUSTER=c15-lab05
FAILED=0
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" && pass "cluster $CLUSTER exists" || { fail "cluster $CLUSTER does not exist"; exit 1; }
kubectl config use-context "kind-$CLUSTER" >/dev/null 2>&1
N="kubectl -n lab05"

img=$($N get deploy orders-api -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null)
[ "$img" = "nginx:1.30.6-alpine" ] && pass "orders-api runs the good v2 image ($img)" || fail "orders-api image is '$img', expected nginx:1.30.6-alpine after the rollback"

ready=$($N get deploy orders-api -o jsonpath='{.status.readyReplicas}' 2>/dev/null)
[ "${ready:-0}" = "3" ] && pass "3 ready replicas" || fail "${ready:-0} ready replicas, expected 3"

rev=$($N rollout history deploy/orders-api 2>/dev/null | grep -c '^[0-9]')
[ "${rev:-0}" -ge 3 ] && pass "rollout history has $rev revisions" || fail "rollout history has ${rev:-0} revisions, expected at least 3"

imgs=$($N get rs -o jsonpath='{.items[*].spec.template.spec.containers[0].image}' 2>/dev/null)
case "$imgs" in *broken*) pass "a ReplicaSet for the broken v3 exists in the history";; *) fail "no ReplicaSet with the broken image found (did you roll out v3?)";; esac

if $N get pod loadloop >/dev/null 2>&1; then
  ok=$($N logs loadloop 2>/dev/null | grep -c ' OK ')
  bad=$($N logs loadloop 2>/dev/null | grep -c ' FAIL$')
  [ "${ok:-0}" -ge 100 ] && pass "loop recorded $ok successful requests" || fail "loop recorded only ${ok:-0} successful requests"
  [ "${bad:-0}" = "0" ] && pass "zero failed requests during v2, v3 and the rollback" || fail "$bad failed requests recorded"
  $N logs loadloop 2>/dev/null | grep -q 'nginx/1.30.5' && $N logs loadloop 2>/dev/null | grep -q 'nginx/1.30.6' \
    && pass "loop saw both v1 and v2 responses (the rollout happened under load)" || fail "loop did not see both nginx/1.30.5 and nginx/1.30.6 Server headers"
else
  fail "pod loadloop does not exist"
fi

[ "$FAILED" = "0" ] && { echo "All checks passed."; exit 0; } || { echo "Some checks failed."; exit 1; }
