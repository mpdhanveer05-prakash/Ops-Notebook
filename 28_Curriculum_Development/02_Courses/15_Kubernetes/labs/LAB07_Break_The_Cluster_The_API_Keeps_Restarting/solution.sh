#!/usr/bin/env bash
# C15-LAB07 reference solution: applies the fixed state and writes an incident note.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab07}"
CLUSTER=c15-lab07
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || bash "$HERE/setup.sh"
kubectl config use-context "kind-$CLUSTER" >/dev/null
mkdir -p "$WORK_DIR"
N="kubectl -n lab07"

# Fix 4: the quota blocks the worker. Fix 3: ORDERS_MEMORY_LEAK. Fix 2: startup window. Fix 1: liveness port. Plus requests and limits.
kubectl apply -f "$HERE/files/fixed.yaml"
# The ConfigMap is read as an environment variable, so the pods must be recreated to see the change.
$N rollout restart deploy/orders-api deploy/inventory-api deploy/web >/dev/null
for d in orders-api inventory-api web worker; do wait_rollout lab07 "$d" 240s; done
$N get pods
cat > "$WORK_DIR/incident.md" <<'NOTE'
# Incident note: orders fail intermittently

## Symptom
Orders failed intermittently, the worker never ran, and pods kept restarting in namespace lab07.

## Causes
1. orders-api liveness probe checked port 3001 while the app listens on 3000, so the kubelet killed healthy containers every ~15 seconds (events: Liveness probe failed, connection refused, then Killing).
2. inventory-api needs about 25 seconds to start but the startup probe allowed only 15 seconds (3 failures at 5 s), so it was killed before it ever became ready.
3. ORDERS_MEMORY_LEAK=1 in the ConfigMap with a 64Mi memory limit: after about 20 seconds the container was OOMKilled (exit code 137).
4. The namespace ResourceQuota allowed 5 pods, so the worker Deployment could not create its pod (event FailedCreate: exceeded quota).

## Fix
Liveness port corrected to 3000; startup probe failureThreshold raised to 12 (60 s window); ORDERS_MEMORY_LEAK set to 0 and the pods restarted; quota raised to 10 pods; requests and limits set on every container.

## Prevention
Probe ports checked in CI against the container port; a startup probe sized from measured start-up time; failure switches kept out of production configuration; quota headroom alert; requests and limits required by policy.
NOTE
