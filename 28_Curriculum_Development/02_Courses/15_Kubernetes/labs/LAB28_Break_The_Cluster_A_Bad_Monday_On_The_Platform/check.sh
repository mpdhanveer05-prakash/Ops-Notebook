#!/usr/bin/env bash
# C15-LAB28 check (health script): nodes Ready, DNS works, webhook no longer blocks Pods, CI can deploy, agents run, postmortem written.
# Must FAIL after setup.sh and PASS after the fixes (or solution.sh).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab28}"
kubectl config use-context kind-c15-lab28 >/dev/null 2>&1 || { echo "FAIL cluster kind-c15-lab28 not found; run setup.sh"; exit 1; }

not_ready=$(kubectl get nodes --no-headers 2>/dev/null | awk '$2 != "Ready" {print $1}' | tr '\n' ' ')
if [ -z "$not_ready" ]; then pass "all nodes are Ready"; else fail "nodes not Ready: $not_ready"; fi

coredns_ready() { [ "$(kubectl -n kube-system get deploy coredns -o jsonpath='{.status.readyReplicas}' 2>/dev/null)" -ge 1 ] 2>/dev/null; }
if retry 12 5 coredns_ready; then pass "CoreDNS has ready replicas"; else fail "CoreDNS has no ready replicas"; fi
dns_ok() { kubectl -n brewbase exec deploy/orders-api -- nslookup kubernetes.default.svc.cluster.local; }
if retry 6 5 dns_ok; then pass "in-cluster DNS resolves kubernetes.default"; else fail "in-cluster DNS lookup fails"; fi

pod_create() { kubectl -n brewbase run "probe-$$" --image=docker.io/library/busybox:1.36 --dry-run=server -o name -- sleep 1; }
if retry 6 5 pod_create; then pass "Pod creation in brewbase is accepted by admission"; else fail "Pod creation in brewbase is rejected (admission webhook?)"; fi

client_ok() { [ "$(kubectl -n brewbase get deploy client -o jsonpath='{.status.availableReplicas}' 2>/dev/null)" = "1" ]; }
if retry 18 5 client_ok; then pass "client Deployment is available after the restart"; else fail "client Deployment is not available"; fi
last=$(kubectl -n brewbase logs deploy/client --tail=1 2>/dev/null)
if echo "$last" | grep -q "orders=ok"; then pass "client reaches orders-api by name ($last)"; else fail "client cannot reach orders-api ($last)"; fi

ans=$(kubectl auth can-i patch deployments -n brewbase --as=system:serviceaccount:brewbase:ci-deployer 2>/dev/null)
if [ "$ans" = "yes" ]; then pass "ci-deployer can patch deployments in brewbase"; else fail "ci-deployer cannot patch deployments in brewbase"; fi

agents_ok() { [ "$(kubectl -n agents get ds node-agent -o jsonpath='{.status.numberReady}' 2>/dev/null)" = "$(kubectl -n agents get ds node-agent -o jsonpath='{.status.desiredNumberScheduled}' 2>/dev/null)" ] && [ "$(kubectl -n agents get ds node-agent -o jsonpath='{.status.desiredNumberScheduled}' 2>/dev/null)" -ge 1 ]; }
if retry 18 5 agents_ok; then pass "privileged node agents are running on every worker"; else fail "node-agent DaemonSet is not fully ready"; fi

pm="$LAB_DIR/postmortem.md"
if [ -f "$pm" ]; then
  words=$(wc -w < "$pm")
  miss=""
  for h in Summary Impact Timeline Root Action; do grep -qi "^## .*$h" "$pm" || miss="$miss $h"; done
  if [ "$words" -ge 120 ] && [ -z "$miss" ]; then pass "postmortem draft has $words words and all sections"; else fail "postmortem draft needs at least 120 words and sections (missing:${miss:- none}; words: $words)"; fi
else fail "no $pm"; fi
finish
