#!/usr/bin/env bash
# C15-LAB08 setup: pinned tools, a three-node kind cluster, namespace lab08, and the starter manifests in the work folder.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab08}"
CLUSTER=c15-lab08
ensure_tools
mkdir -p "$WORK_DIR"
create_cluster "$CLUSTER" "$HERE/files/kind-config.yaml"
kubectl create namespace lab08 --dry-run=client -o yaml | kubectl apply -f -
cp "$HERE"/files/*.yaml "$WORK_DIR/"
rm -f "$WORK_DIR/kind-config.yaml"
say "Ready. Manifests are in $WORK_DIR. Deploy in this order: migrate-job.yaml (wait for completion), api.yaml, stock-report-cronjob.yaml, node-agent-daemonset.yaml; optionally indexed-job.yaml and flaky-job.yaml."
