#!/usr/bin/env bash
# C15-LAB02 setup: pinned tools, a two-node kind cluster and a small Deployment to investigate.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab02}"
CLUSTER=c15-lab02
ensure_tools
mkdir -p "$WORK_DIR"
create_cluster "$CLUSTER" "$HERE/files/kind-config.yaml"
kubectl create deployment web --image=nginx:1.30.6-alpine --replicas=2 --dry-run=client -o yaml | kubectl apply -f -
wait_rollout default web
cat > "$WORK_DIR/trace.md" <<'TRACE'
# Trace of a pod's creation (fill in)

| Step | What happened | Component | API object or file involved | Evidence (command) |
|---|---|---|---|---|
TRACE
say "Cluster $CLUSTER is ready. Fill in $WORK_DIR/trace.md (at least 8 rows) and save the Pending evidence to $WORK_DIR/pending.txt."
