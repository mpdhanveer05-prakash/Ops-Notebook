#!/usr/bin/env bash
# C15-LAB15 setup: loads 500 orders, simulates a maintenance that leaves the data on a Retained PV, then injects four faults.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab15
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab15}"
k() { kubectl --context "$CTX" "$@"; }
kb() { kubectl --context "$CTX" -n brewbase "$@"; }
mkdir -p "$LAB_DIR/manifests"

ensure_tools
make_cluster "$CLUSTER"

echo "== phase 1: a healthy database with 500 orders"
k apply -f "$HERE/files/initial.yaml" >/dev/null
kb rollout status statefulset/postgres --timeout=300s
kb exec postgres-0 -- psql -U postgres -d brewbase -c "CREATE TABLE IF NOT EXISTS orders AS SELECT g AS id, 'latte' AS item FROM generate_series(1,500) g" >/dev/null
COUNT="$(kb exec postgres-0 -- psql -U postgres -d brewbase -tAc 'SELECT count(*) FROM orders' | tr -d '[:space:]')"
echo "$COUNT" >"$LAB_DIR/pre-incident-order-count.txt"
echo "orders before the incident: $COUNT"

echo "== phase 2: maintenance. Someone set Retain, then removed the StatefulSet and the claim"
PV="$(kb get pvc data-postgres-0 -o jsonpath='{.spec.volumeName}')"
k patch pv "$PV" -p '{"spec":{"persistentVolumeReclaimPolicy":"Retain"}}' >/dev/null
kb delete statefulset postgres --wait=true >/dev/null
kb delete pvc data-postgres-0 --wait=true >/dev/null
wait_for "the PV to become Released" 60 bash -c "[ \"\$(kubectl --context $CTX get pv $PV -o jsonpath='{.status.phase}')\" = Released ]"
k get namespace brewbase -o jsonpath='{.metadata.uid}' >"$LAB_DIR/.ns-uid"
# fault 1: the default StorageClass annotation is gone
k annotate storageclass standard storageclass.kubernetes.io/is-default-class- >/dev/null || true

echo "== phase 3: redeploy from the repository"
cp "$HERE/files/broken.yaml" "$LAB_DIR/manifests/brewbase.yaml"
kb apply -f "$LAB_DIR/manifests/brewbase.yaml" >/dev/null || true

cat <<EOF

After last night's maintenance the Brewbase stack was redeployed from ~/c15-lab15/manifests/brewbase.yaml.
Context: kind-c15-lab15, namespace brewbase. Before the incident the orders table held $COUNT orders.
Symptoms: postgres-0 is Pending, orders-api keeps restarting, reports will not run.
Restore service WITHOUT losing orders, then back up the namespace, delete it, restore it and verify the count.
Write ~/c15-lab15/incident.md and ~/c15-lab15/backup-plan.md.
EOF
