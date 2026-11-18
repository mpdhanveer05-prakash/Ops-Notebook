#!/usr/bin/env bash
# C15-LAB23 setup (BROKEN START): four-node kind cluster, simulated zones, a leftover taint, and five scheduling faults.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
ensure_tools
cluster_up c15-lab23 "$HERE/files/kind-config.yaml"

kubectl label --overwrite node c15-lab23-worker  topology.kubernetes.io/zone=zone-a
kubectl label --overwrite node c15-lab23-worker2 topology.kubernetes.io/zone=zone-a
kubectl label --overwrite node c15-lab23-worker3 topology.kubernetes.io/zone=zone-b
# fault 1: a maintenance taint that was never removed
kubectl taint node c15-lab23-worker3 maintenance=true:NoSchedule --overwrite
kubectl apply -f "$HERE/files/broken.yaml"
echo "Setup complete. Several workloads are Pending or have no pods. Start with: kubectl get pods -A"
