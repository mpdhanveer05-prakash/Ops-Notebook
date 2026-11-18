#!/usr/bin/env bash
# C15-LAB06 reference solution: Secret + ConfigMap wiring, propagation experiment, restart for env changes.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab06}"
CLUSTER=c15-lab06
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || bash "$HERE/setup.sh"
kubectl config use-context "kind-$CLUSTER" >/dev/null
N="kubectl -n lab06"

kubectl apply -f "$HERE/files/brewbase-config.yaml"
wait_rollout lab06 orders-api 180s
wait_rollout lab06 inventory-api 180s

# Change both settings in the ConfigMap: the file value and the env value.
$N patch configmap brewbase-config --type merge -p '{"data":{"APP_MODE":"live","settings.json":"{\"max_items\": 20, \"banner\": \"autumn\"}\n"}}'

# The mounted file updates in place (no restart); wait for propagation (kubelet sync plus cache, usually under 90 s).
pod="$($N get pods -l app.kubernetes.io/name=orders-api -o jsonpath='{.items[0].metadata.name}')"
for _ in $(seq 1 60); do
  $N exec "$pod" -- wget -qO- localhost:3000/settings.json 2>/dev/null | grep -q autumn && break
  sleep 5
done
echo "file after propagation:"; $N exec "$pod" -- wget -qO- localhost:3000/settings.json
echo "env still old (needs restart):"; $N exec "$pod" -- wget -qO- localhost:3000/env.txt

# Environment variables are read at start: restart the Deployments.
$N rollout restart deploy/orders-api deploy/inventory-api
wait_rollout lab06 orders-api 180s
wait_rollout lab06 inventory-api 180s
for p in $($N get pods -o name); do $N exec "$p" -- wget -qO- localhost:3000/env.txt; done
echo "- Mounted ConfigMap files update without a restart (after a delay); environment variables need a restart." > "$WORK_DIR/notes.md"
