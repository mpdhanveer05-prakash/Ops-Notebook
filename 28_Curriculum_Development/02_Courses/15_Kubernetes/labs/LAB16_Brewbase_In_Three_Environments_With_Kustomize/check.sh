#!/usr/bin/env bash
# C15-LAB16 check: overlays render, dev and prod are applied, diffs are empty, differences are as specified.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab16
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab16}"
K="$LAB_DIR/kustomize"
k() { kubectl --context "$CTX" "$@"; }

if [ "${1:-}" = "--cleaned" ]; then
  if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then fail "cluster $CLUSTER still exists"; else pass "cluster $CLUSTER is gone"; fi
  finish
fi
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || { echo "FAIL no kind cluster $CLUSTER (run setup.sh)"; exit 1; }

for env in dev staging prod; do
  if k kustomize "$K/overlays/$env" >/dev/null 2>&1; then pass "overlay $env renders"; else fail "overlay $env does not render (kubectl kustomize $K/overlays/$env)"; fi
done

rep() { k -n "$1" get deployment "$2" -o jsonpath='{.spec.replicas}' 2>/dev/null; }
img() { k -n "$1" get deployment "$2" -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null; }
[ "$(rep brewbase-dev web)/$(rep brewbase-dev orders-api)/$(rep brewbase-dev inventory-api)" = "1/1/1" ] && pass "dev replicas 1/1/1" || fail "dev replicas are not 1/1/1"
[ "$(rep brewbase-prod web)/$(rep brewbase-prod orders-api)/$(rep brewbase-prod inventory-api)" = "3/3/2" ] && pass "prod replicas 3/3/2" || fail "prod replicas are not 3/3/2"
[ "$(img brewbase-prod web)" = "hashicorp/http-echo:1.0" ] && pass "prod image tag is 1.0" || fail "prod web image is '$(img brewbase-prod web)'"
[ "$(img brewbase-dev web)" != "hashicorp/http-echo:1.0" ] && pass "dev keeps the base image tag" || fail "dev should not use the prod image tag"

for ns in brewbase-dev brewbase-prod; do
  BAD="$(k -n "$ns" get deployment -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.status.availableReplicas}{" "}{.spec.replicas}{"\n"}{end}' 2>/dev/null | awk '$2 != $3')"
  [ -z "$BAD" ] && [ -n "$(k -n "$ns" get deployment -o name 2>/dev/null)" ] && pass "all Deployments in $ns are Available" || fail "Deployments not available in $ns: $BAD"
done

k -n brewbase-prod get pdb >/dev/null 2>&1 && [ -n "$(k -n brewbase-prod get pdb -o name 2>/dev/null)" ] && pass "prod has a PodDisruptionBudget" || fail "prod has no PodDisruptionBudget"
[ -z "$(k -n brewbase-dev get pdb -o name 2>/dev/null)" ] && pass "dev has no PodDisruptionBudget" || fail "dev should not have a PodDisruptionBudget"

cmv() { k -n "$1" get configmap -o jsonpath='{.items[*].data.LOG_LEVEL}' 2>/dev/null; }
[ "$(cmv brewbase-prod)" = "warn" ] && pass "prod ConfigMap LOG_LEVEL=warn" || fail "prod LOG_LEVEL is '$(cmv brewbase-prod)'"
[ "$(cmv brewbase-dev)" = "info" ] && pass "dev ConfigMap LOG_LEVEL=info" || fail "dev LOG_LEVEL is '$(cmv brewbase-dev)'"

for env in dev prod; do
  k diff -k "$K/overlays/$env" >/dev/null 2>&1; RC=$?
  [ "$RC" = "0" ] && pass "kubectl diff -k overlays/$env is empty" || fail "kubectl diff -k overlays/$env exit code $RC (1 = differences; apply the overlay)"
done

[ -s "$LAB_DIR/differences.txt" ] && pass "differences.txt exists" || fail "no $LAB_DIR/differences.txt (diff the rendered dev and prod)"
finish
