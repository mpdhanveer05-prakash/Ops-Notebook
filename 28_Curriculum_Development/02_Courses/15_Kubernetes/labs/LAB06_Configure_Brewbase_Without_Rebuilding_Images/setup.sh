#!/usr/bin/env bash
# C15-LAB06 setup: cluster and the "before" Brewbase stand-ins that carry credentials in the Deployment specs.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab06}"
CLUSTER=c15-lab06
ensure_tools
mkdir -p "$WORK_DIR"
create_cluster "$CLUSTER" "$HERE/files/kind-config.yaml"
kubectl apply -f "$HERE/files/brewbase-before.yaml"
wait_rollout lab06 orders-api 180s
wait_rollout lab06 inventory-api 180s
cp "$HERE/files/brewbase-before.yaml" "$WORK_DIR/brewbase.yaml"
say "Starting state applied. Edit $WORK_DIR/brewbase.yaml: move APP_MODE into the ConfigMap, the credentials into a Secret, then change the banner setting."
