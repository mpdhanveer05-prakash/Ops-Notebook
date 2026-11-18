#!/usr/bin/env bash
# C15-LAB04 check: prints PASS/FAIL lines; exits non-zero if any check fails.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
CLUSTER=c15-lab04
FAILED=0
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" && pass "cluster $CLUSTER exists" || { fail "cluster $CLUSTER does not exist"; exit 1; }
kubectl config use-context "kind-$CLUSTER" >/dev/null 2>&1
K="kubectl -n lab04"

ready=$($K get deploy orders-api -o jsonpath='{.status.readyReplicas}' 2>/dev/null)
[ "${ready:-0}" -ge 2 ] && pass "orders-api has $ready ready replicas" || fail "orders-api has ${ready:-0} ready replicas (need 2)"

names=$($K get deploy orders-api -o jsonpath='{.spec.template.spec.initContainers[*].name}' 2>/dev/null)
case " $names " in *" wait-for-db "*) pass "init container wait-for-db present";; *) fail "no init container named wait-for-db";; esac

pols=$($K get deploy orders-api -o jsonpath='{.spec.template.spec.initContainers[*].restartPolicy}' 2>/dev/null)
case "$pols" in *Always*) pass "a native sidecar (init container with restartPolicy Always) is defined";; *) fail "no init container with restartPolicy: Always";; esac

pre=$($K get deploy orders-api -o jsonpath='{.spec.template.spec.containers[0].lifecycle.preStop}' 2>/dev/null)
[ -n "$pre" ] && pass "preStop hook defined" || fail "no preStop hook on the orders-api container"

tg=$($K get deploy orders-api -o jsonpath='{.spec.template.spec.terminationGracePeriodSeconds}' 2>/dev/null)
[ -n "$tg" ] && pass "terminationGracePeriodSeconds is $tg" || fail "terminationGracePeriodSeconds not set"

$K logs deploy/orders-api -c log-tail --tail=5 2>/dev/null | grep -q heartbeat && pass "sidecar log-tail shows the application's heartbeat log" || fail "sidecar log-tail shows no heartbeat lines"

eph=$($K get pod pausebox -o jsonpath='{.spec.ephemeralContainers[*].name}' 2>/dev/null)
[ -n "$eph" ] && pass "ephemeral debug container attached to pausebox ($eph)" || fail "no ephemeral container on pod pausebox"

if $K get pod loadloop >/dev/null 2>&1; then
  ok=$($K logs loadloop 2>/dev/null | grep -c ' OK$')
  bad=$($K logs loadloop 2>/dev/null | grep -c ' FAIL$')
  [ "${ok:-0}" -ge 50 ] && pass "request loop recorded $ok successful requests" || fail "request loop recorded only ${ok:-0} successful requests"
  [ "${bad:-0}" = "0" ] && pass "zero failed requests in the loop" || fail "$bad failed requests in the loop"
  kills=$($K get events --field-selector reason=Killing -o jsonpath='{.items[*].involvedObject.name}' 2>/dev/null | tr ' ' '\n' | grep -c '^orders-api-')
  [ "${kills:-0}" -ge 1 ] && pass "an orders-api pod was deleted while the loop ran" || fail "no orders-api pod deletion recorded (delete one while the loop runs)"
else
  fail "pod loadloop does not exist (kubectl apply -f files/loadloop.yaml)"
fi

[ "$FAILED" = "0" ] && { echo "All checks passed."; exit 0; } || { echo "Some checks failed."; exit 1; }
