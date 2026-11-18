#!/usr/bin/env bash
# C15-LAB07 setup (BROKEN START): creates the cluster and a Brewbase namespace with four hidden faults.
# The learner is only told the symptom: "orders fail intermittently".
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab07}"
CLUSTER=c15-lab07
ensure_tools
mkdir -p "$WORK_DIR"
create_cluster "$CLUSTER" "$HERE/files/kind-config.yaml"
kubectl apply -f "$HERE/files/broken-stage1.yaml"
# Wait until the first five pods exist, so that the quota (5 pods, loadgen included) is full before the worker is created.
for _ in $(seq 1 60); do
  n=$(kubectl -n lab07 get pods --no-headers 2>/dev/null | wc -l)
  [ "$n" -ge 5 ] && break
  sleep 2
done
kubectl apply -f "$HERE/files/broken-stage2-worker.yaml"
cat <<MSG

Symptom report from the Brewbase testers (namespace lab07):
  "Orders fail intermittently, the barista board never updates, and the pods keep changing."
You are on call. Start with: kubectl -n lab07 get pods ; kubectl -n lab07 get events --sort-by=.metadata.creationTimestamp
Write your incident note to $WORK_DIR/incident.md (sections: Symptom, Causes, Fix, Prevention), then run: bash check.sh
MSG
