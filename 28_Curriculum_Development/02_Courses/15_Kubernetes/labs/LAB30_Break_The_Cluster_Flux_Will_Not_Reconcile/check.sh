#!/usr/bin/env bash
# C15-LAB30 check: every Flux Kustomization and HelmRelease Ready, CRD and custom resource present, SOPS secret decrypted in-cluster.
# Fails after setup.sh (broken start) and passes after solution.sh. Use --cleaned after cleanup.sh.
set -uo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

if [ "${1:-}" = "--cleaned" ]; then
  kind get clusters 2>/dev/null | grep -qx c15-flux && fail "kind cluster c15-flux still exists" || pass "kind cluster c15-flux removed"
  [ -d "$LAB_DIR/.work" ] && fail ".work still exists" || pass "working directory removed"
  [ "$FAILS" -eq 0 ] && exit 0 || exit 1
fi

K="kubectl --context kind-c15-flux"
for ks in flux-system infra-crds infra-config apps-dev apps-staging; do
  st="$($K -n flux-system get kustomization "$ks" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)"
  if [ "$st" = "True" ]; then pass "kustomization $ks is Ready"; else fail "kustomization $ks Ready='${st:-missing}'"; fi
done
for ns in dev staging; do
  st="$($K -n "$ns" get helmrelease web -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)"
  if [ "$st" = "True" ]; then pass "helmrelease $ns/web is Ready"; else fail "helmrelease $ns/web Ready='${st:-missing}'"; fi
done
$K get crd shopbanners.brewbase.example.com >/dev/null 2>&1 && pass "CRD shopbanners.brewbase.example.com exists" || fail "CRD shopbanners.brewbase.example.com missing"
$K -n default get shopbanner welcome >/dev/null 2>&1 && pass "ShopBanner welcome exists" || fail "ShopBanner welcome missing"
pw="$($K -n dev get secret orders-db -o jsonpath='{.data.password}' 2>/dev/null | base64 -d 2>/dev/null || true)"
if [ -n "$pw" ] && [ "${pw#ENC[}" = "$pw" ]; then pass "secret dev/orders-db decrypted in the cluster"; else fail "secret dev/orders-db missing or still encrypted"; fi
rep="$($K -n staging get deployment web -o jsonpath='{.spec.replicas}' 2>/dev/null || true)"
[ "$rep" = "2" ] && pass "staging/web has 2 replicas" || fail "staging/web replicas '${rep:-none}' (want 2)"

if [ "$FAILS" -eq 0 ]; then echo "All checks passed."; exit 0; fi
echo "$FAILS check(s) failed."; exit 1
