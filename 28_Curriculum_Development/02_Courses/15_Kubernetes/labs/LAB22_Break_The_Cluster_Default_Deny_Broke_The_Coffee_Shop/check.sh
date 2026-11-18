#!/usr/bin/env bash
# C15-LAB22 check: order flow works, scrape works, an outsider is blocked, default deny remains, etcd holds ciphertext.
# Must FAIL after setup.sh and PASS after the fixes (or solution.sh).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
NODE=c15-lab22-control-plane
kubectl config use-context kind-c15-lab22 >/dev/null 2>&1 || { echo "FAIL cluster kind-c15-lab22 not found; run setup.sh"; exit 1; }

last_line() { kubectl -n "$1" logs "deploy/$2" --tail=1 2>/dev/null; }
worker_ok()  { last_line brewbase worker | grep -q "config=200 inventory=200 queue=200"; }
scraper_ok() { last_line monitoring scraper | grep -q "scrape=200"; }

if retry 12 5 worker_ok; then pass "worker: config=200 inventory=200 queue=200 (order flow works)"; else fail "worker is failing: $(last_line brewbase worker)"; fi
if retry 6 5 scraper_ok; then pass "scraper in monitoring reaches orders-api (scrape=200)"; else fail "scraper is failing: $(last_line monitoring scraper)"; fi

expect "default-deny-all policy still exists" kubectl -n brewbase get networkpolicy default-deny-all
pol=$(kubectl -n brewbase get networkpolicy default-deny-all -o jsonpath='{.spec.policyTypes}' 2>/dev/null)
if echo "$pol" | grep -q Egress && echo "$pol" | grep -q Ingress; then pass "default deny still covers ingress and egress"; else fail "default deny no longer covers both directions ($pol)"; fi

out=$(kubectl -n default run "intruder-$$" --rm -i --restart=Never --pod-running-timeout=180s --image=docker.io/curlimages/curl:8.10.1 --command -- \
  curl -s -m 4 -o /dev/null -w '%{http_code}' http://orders-api.brewbase.svc:8080/ 2>/dev/null || true)
if echo "$out" | grep -q "000"; then pass "a pod in the default namespace is blocked from orders-api"; else fail "the outsider pod got an answer ('$out')"; fi

raw=$(docker exec "$NODE" sh -c 'crictl exec "$(crictl ps --name etcd -q | head -1)" etcdctl --endpoints=https://127.0.0.1:2379 --cacert=/etc/kubernetes/pki/etcd/ca.crt --cert=/etc/kubernetes/pki/etcd/server.crt --key=/etc/kubernetes/pki/etcd/server.key get /registry/secrets/brewbase/db-credentials --print-value-only' 2>/dev/null | head -c 200 | tr -c '[:print:]' '.')
if echo "$raw" | grep -q "k8s:enc:secretbox:v1:key1"; then pass "etcd stores db-credentials as secretbox ciphertext"; else fail "etcd value is not encrypted: ${raw:0:60}"; fi
finish
