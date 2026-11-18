#!/usr/bin/env bash
# C15-LAB15 check: workloads healthy, orders preserved after the namespace restore, backup present, notes written.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab15
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab15}"
k() { kubectl --context "$CTX" "$@"; }
kb() { kubectl --context "$CTX" -n brewbase "$@"; }

if [ "${1:-}" = "--cleaned" ]; then
  if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then fail "cluster $CLUSTER still exists"; else pass "cluster $CLUSTER is gone"; fi
  finish
fi
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || { echo "FAIL no kind cluster $CLUSTER (run setup.sh)"; exit 1; }

DEF="$(k get storageclass -o jsonpath='{range .items[?(@.metadata.annotations.storageclass\.kubernetes\.io/is-default-class=="true")]}{.metadata.name}{end}' 2>/dev/null)"
[ -n "$DEF" ] && pass "a default StorageClass exists ($DEF)" || fail "no default StorageClass"

R="$(kb get pod postgres-0 -o jsonpath='{.status.containerStatuses[0].ready}' 2>/dev/null)"
[ "$R" = "true" ] && pass "postgres-0 is Ready" || fail "postgres-0 is not Ready"
for d in orders-api reports; do
  A="$(kb get deployment "$d" -o jsonpath='{.status.availableReplicas}' 2>/dev/null)"
  [ "${A:-0}" -ge 1 ] && pass "deployment $d is available" || fail "deployment $d is not available"
done

PRE="$(cat "$LAB_DIR/pre-incident-order-count.txt" 2>/dev/null || echo "")"
NOW="$(kb exec postgres-0 -- psql -U postgres -d brewbase -tAc 'SELECT count(*) FROM orders' 2>/dev/null | tr -d '[:space:]')"
if [ -n "$PRE" ] && [ "$NOW" = "$PRE" ]; then pass "order count $NOW matches the pre-incident count"; else fail "order count is '$NOW', expected '$PRE'"; fi

OLD="$(cat "$LAB_DIR/.ns-uid" 2>/dev/null || echo none)"
CUR="$(k get namespace brewbase -o jsonpath='{.metadata.uid}' 2>/dev/null)"
if [ -n "$CUR" ] && [ "$CUR" != "$OLD" ]; then pass "namespace brewbase was recreated (new UID): the restore drill was done"; else fail "namespace brewbase has the original UID: delete it and restore it from your backup"; fi

[ -s "$LAB_DIR/backup/brewbase.dump" ] && pass "backup/brewbase.dump exists and is not empty" || fail "no backup/brewbase.dump"

F="$LAB_DIR/incident.md"
if [ -f "$F" ]; then
  M=""
  for h in "## Symptom" "## Timeline" "## Causes" "## Fix" "## Prevention"; do grep -q "^$h" "$F" || M="$M '$h'"; done
  grep -qi "default" "$F" || M="$M default-storageclass"
  grep -qiE "class name|standard-ssd|not found" "$F" || M="$M wrong-class"
  grep -qiE "fsgroup|permission" "$F" || M="$M fsGroup"
  grep -qiE "sizeLimit|No space|tmpfs|emptyDir" "$F" || M="$M full-volume"
  [ -z "$M" ] && pass "incident.md has five sections and names the four faults" || fail "incident.md incomplete:$M"
else fail "no $F"; fi
P="$LAB_DIR/backup-plan.md"
if [ -f "$P" ] && grep -qi "RPO" "$P" && grep -qi "RTO" "$P"; then pass "backup-plan.md states RPO and RTO"; else fail "backup-plan.md missing or lacks RPO/RTO"; fi
finish
