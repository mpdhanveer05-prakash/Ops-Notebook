#!/usr/bin/env bash
# C15-LAB09 check: prints PASS/FAIL lines; exits non-zero if any check fails.
# AUTHORING NOTE: written without Docker and not run end to end. Syntax-checked only (bash -n).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
CLUSTER="${CLUSTER:-c15-lab09}"
FAILED=0
export PATH="$BIN_DIR:$PATH"

# --- Cluster ---
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" \
  && pass "cluster $CLUSTER exists" \
  || { fail "cluster $CLUSTER does not exist"; exit 1; }
kubectl config use-context "kind-$CLUSTER" >/dev/null 2>&1

nodes=$(kubectl get nodes --no-headers 2>/dev/null | wc -l)
[ "$nodes" -ge 2 ] && pass "$nodes nodes found" || fail "expected at least 2 nodes, found $nodes"

notready=$(kubectl get nodes --no-headers 2>/dev/null | awk '$2 != "Ready"' | wc -l)
[ "$notready" = "0" ] && pass "all nodes Ready" || fail "$notready node(s) not Ready"

# --- Namespace ---
kubectl get ns brewbase >/dev/null 2>&1 \
  && pass "namespace brewbase exists" \
  || { fail "namespace brewbase does not exist"; exit 1; }

# --- ClusterIP Services ---
for svc in orders-api inventory-api valkey rabbitmq; do
  svc_type=$(kubectl get svc "$svc" -n brewbase -o jsonpath='{.spec.type}' 2>/dev/null || echo "")
  if [ "$svc_type" = "ClusterIP" ]; then
    pass "Service $svc is ClusterIP"
    eps=$(kubectl get endpointslices -n brewbase -l "kubernetes.io/service-name=$svc" \
            -o jsonpath='{.items[*].endpoints[*].conditions.ready}' 2>/dev/null | tr ' ' '\n' | grep -c "true" || echo "0")
    [ "$eps" -ge 1 ] && pass "Service $svc has at least 1 ready endpoint" \
      || fail "Service $svc has no ready endpoints (expected at least 1)"
  else
    fail "Service $svc type is '${svc_type:-not found}', expected ClusterIP"
  fi
done

# --- Headless Service ---
pg_cluster_ip=$(kubectl get svc postgres-headless -n brewbase -o jsonpath='{.spec.clusterIP}' 2>/dev/null || echo "")
if [ "$pg_cluster_ip" = "None" ]; then
  pass "Service postgres-headless is headless (clusterIP: None)"
elif [ -z "$pg_cluster_ip" ]; then
  fail "Service postgres-headless does not exist"
else
  fail "Service postgres-headless has clusterIP $pg_cluster_ip, expected None"
fi

# --- LoadBalancer Service ---
web_type=$(kubectl get svc brewbase-web -n brewbase -o jsonpath='{.spec.type}' 2>/dev/null || echo "")
if [ "$web_type" = "LoadBalancer" ]; then
  pass "Service brewbase-web is LoadBalancer"
  lb_ip=$(kubectl get svc brewbase-web -n brewbase -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || echo "")
  if [ -n "$lb_ip" ]; then
    pass "brewbase-web LoadBalancer IP is $lb_ip"
    code=$(curl -s -o /dev/null -m 10 -w '%{http_code}' "http://${lb_ip}/" 2>/dev/null || echo "000")
    [ "$code" = "200" ] && pass "curl http://${lb_ip}/ returns 200" || fail "curl http://${lb_ip}/ returned $code"
  else
    fail "brewbase-web LoadBalancer has no external IP (is cloud-provider-kind running?)"
  fi
else
  fail "Service brewbase-web type is '${web_type:-not found}', expected LoadBalancer"
fi

[ "$FAILED" = "0" ] && { echo "All checks passed."; exit 0; } || { echo "Some checks failed."; exit 1; }
