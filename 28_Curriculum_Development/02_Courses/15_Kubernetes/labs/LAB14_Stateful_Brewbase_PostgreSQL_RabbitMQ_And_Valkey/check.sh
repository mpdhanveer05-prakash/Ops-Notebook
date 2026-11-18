#!/usr/bin/env bash
# C15-LAB14 check: StatefulSet identity, Valkey persistence, CNPG failover, 20 orders, partitioned RabbitMQ update, report.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab14
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab14}"
kb() { kubectl --context "$CTX" -n brewbase "$@"; }

if [ "${1:-}" = "--cleaned" ]; then
  if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then fail "cluster $CLUSTER still exists"; else pass "cluster $CLUSTER is gone"; fi
  finish
fi
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || { echo "FAIL no kind cluster $CLUSTER (run setup.sh)"; exit 1; }

RDY="$(kb get sts rabbitmq -o jsonpath='{.status.readyReplicas}' 2>/dev/null)"
[ "${RDY:-0}" = "3" ] && pass "RabbitMQ StatefulSet has 3 ready pods" || fail "RabbitMQ ready replicas: ${RDY:-0}"
PVCS="$(kb get pvc -o name 2>/dev/null | grep -c 'data-rabbitmq-[012]$' || true)"
[ "${PVCS:-0}" = "3" ] && pass "PVCs data-rabbitmq-0..2 exist" || fail "expected 3 RabbitMQ PVCs, found ${PVCS:-0}"
RET="$(kb get sts rabbitmq -o jsonpath='{.spec.persistentVolumeClaimRetentionPolicy.whenScaled}/{.spec.persistentVolumeClaimRetentionPolicy.whenDeleted}' 2>/dev/null)"
[ "$RET" = "Delete/Retain" ] && pass "RabbitMQ PVC retention is whenScaled=Delete, whenDeleted=Retain" || fail "RabbitMQ retention policy is '$RET'"

V="$(kb exec valkey-0 -- valkey-cli get brewbase:menu 2>/dev/null | tr -d '[:space:]')"
[ "$V" = "latte-flat-white" ] && pass "Valkey key survived a pod restart" || fail "Valkey key brewbase:menu missing ('$V'); set it, delete valkey-0, read it again"

FIRST="$(cat "$LAB_DIR/first-primary.txt" 2>/dev/null || echo brewbase-db-1)"
CUR="$(kb get cluster brewbase-db -o jsonpath='{.status.currentPrimary}' 2>/dev/null)"
READY="$(kb get cluster brewbase-db -o jsonpath='{.status.readyInstances}' 2>/dev/null)"
[ "${READY:-0}" = "2" ] && pass "CloudNativePG cluster has 2 ready instances" || fail "CNPG ready instances: ${READY:-0}"
[ -n "$CUR" ] && [ "$CUR" != "$FIRST" ] && pass "primary changed from $FIRST to $CUR (failover happened)" || fail "primary is still $FIRST: kill the primary pod"

if [ -n "$CUR" ]; then
  N="$(kb exec "$CUR" -c postgres -- psql -d brewbase -tAc 'SELECT count(*) FROM orders' 2>/dev/null | tr -d '[:space:]')"
  [ "$N" = "20" ] && pass "all 20 orders (10 before, 10 after failover) are present" || fail "orders table has '$N' rows, expected 20"
fi

CURREV="$(kb get sts rabbitmq -o jsonpath='{.status.currentRevision}' 2>/dev/null)"
UPDREV="$(kb get sts rabbitmq -o jsonpath='{.status.updateRevision}' 2>/dev/null)"
H0="$(kb get pod rabbitmq-0 -o jsonpath='{.metadata.labels.controller-revision-hash}' 2>/dev/null)"
H1="$(kb get pod rabbitmq-1 -o jsonpath='{.metadata.labels.controller-revision-hash}' 2>/dev/null)"
H2="$(kb get pod rabbitmq-2 -o jsonpath='{.metadata.labels.controller-revision-hash}' 2>/dev/null)"
if [ -n "$UPDREV" ] && [ "$CURREV" != "$UPDREV" ] && [ "$H2" = "$UPDREV" ] && [ "$H0" = "$CURREV" ] && [ "$H1" = "$CURREV" ]; then
  pass "partitioned update: only rabbitmq-2 runs the new revision"
else fail "expected pods 0,1 on the old revision and pod 2 on the new one (partition 2); got 0=$H0 1=$H1 2=$H2 current=$CURREV update=$UPDREV"; fi

[ -f "$LAB_DIR/stateful-report.md" ] && pass "stateful-report.md exists" || fail "no $LAB_DIR/stateful-report.md"
finish
