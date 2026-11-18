#!/usr/bin/env bash
# C15-LAB03 check: verifies the ten query answers (computed independently from the live cluster), the
# server-side-applied manifest with its field ownership, the recorded conflict and the context namespace.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab03}"
CLUSTER=c15-lab03
FAILED=0

kind get clusters 2>/dev/null | grep -qx "$CLUSTER" && pass "cluster $CLUSTER exists" || { fail "cluster $CLUSTER does not exist"; exit 1; }
kubectl config use-context "kind-$CLUSTER" >/dev/null 2>&1 || true

ans() { grep -E "^$1=" "$WORK_DIR/answers.txt" 2>/dev/null | head -n1 | cut -d= -f2- | tr -d ' \r'; }
expect() { # expect <Qn> <expected> <description>
  local got; got="$(ans "$1")"
  if [ "$got" = "$2" ]; then pass "$1 correct ($3)"; else fail "$1 is '$got', expected something else ($3)"; fi
}

expect Q1 "$(kubectl -n lab03 get pods -l env=prod -o name | wc -l | tr -d ' ')" "pods labelled env=prod"
expect Q2 "$(kubectl -n lab03 get deploy shop-api -o jsonpath='{.spec.template.spec.containers[0].image}')" "image of shop-api"
expect Q3 "$(kubectl -n lab03 get svc shop-web -o jsonpath='{.spec.clusterIP}')" "ClusterIP of shop-web"
expect Q4 "shop-api-test" "Deployment annotated team=orders"
expect Q5 "shop-api,shop-api-test" "backend Deployments, sorted"
expect Q6 "$(kubectl -n lab03 get pods -o jsonpath='{range .items[*]}{.spec.containers[*].name}{"\n"}{end}' | wc -w | tr -d ' ')" "total containers in lab03"
expect Q7 "apps/v1" "apiVersion of Deployment"
expect Q8 "IntOrString" "type of maxSurge in kubectl explain"
expect Q9 "$(kubectl -n lab03 get pods -l app.kubernetes.io/name=shop-api-test -o jsonpath='{.items[0].spec.nodeName}')" "node running shop-api-test"
expect Q10 "lab03" "default namespace of the current context"

ns="$(kubectl config view --minify -o jsonpath='{..namespace}' 2>/dev/null)"
[ "$ns" = "lab03" ] && pass "current context namespace is lab03" || fail "current context namespace is '$ns', expected lab03"

if kubectl -n lab03 get deploy brew-web >/dev/null 2>&1; then
  pass "Deployment brew-web exists"
  mgr="$(kubectl -n lab03 get deploy brew-web --show-managed-fields -o json | python3 -c '
import json,sys
d=json.load(sys.stdin)
for m in d["metadata"]["managedFields"]:
    if m.get("manager")=="student" and m.get("operation")=="Apply" and "f:replicas" in json.dumps(m.get("fieldsV1",{})):
        print("ok")
')"
  [ "$mgr" = "ok" ] && pass "field manager 'student' owns spec.replicas through server-side apply" || fail "manager 'student' does not own spec.replicas via Apply (use --server-side --field-manager=student)"
  rep="$(kubectl -n lab03 get deploy brew-web -o jsonpath='{.spec.replicas}')"
  [ "$rep" = "2" ] && pass "brew-web has replicas 2 (your declaration won the conflict)" || fail "brew-web has replicas $rep, expected 2 after --force-conflicts"
else
  fail "Deployment brew-web does not exist in namespace lab03"
fi

if [ -f "$WORK_DIR/conflict.txt" ] && grep -qi 'conflict' "$WORK_DIR/conflict.txt"; then
  pass "conflict.txt records an apply conflict"
else
  fail "conflict.txt is missing or does not mention a conflict"
fi

[ "$FAILED" = "0" ] && { echo "All checks passed."; exit 0; } || { echo "Some checks failed."; exit 1; }
