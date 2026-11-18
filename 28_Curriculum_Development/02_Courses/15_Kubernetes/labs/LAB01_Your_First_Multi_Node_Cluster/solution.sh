#!/usr/bin/env bash
# C15-LAB01 reference solution: create the cluster, deploy, disrupt, and wait for reconciliation each time.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab01}"
CLUSTER=c15-lab01
[ -f "$WORK_DIR/kind-config.yaml" ] || bash "$HERE/setup.sh"

create_cluster "$CLUSTER" "$WORK_DIR/kind-config.yaml"
kubectl get nodes -o wide

kubectl apply -f "$WORK_DIR/web.yaml"
wait_rollout default web
kubectl get pods -o wide

# Disruption 1: delete one pod; the ReplicaSet controller creates a replacement.
victim="$(kubectl get pods -l app.kubernetes.io/name=web -o name | head -n 1)"
kubectl delete "$victim" --wait=false
kubectl wait --for=condition=Available deploy/web --timeout=60s
wait_rollout default web

# Disruption 2: stop one worker "machine" (a Docker container); pods are evicted after 15 s and rescheduled.
docker stop "${CLUSTER}-worker" >/dev/null
for _ in $(seq 1 60); do
  ready=$(kubectl get deploy web -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
  on_dead=$(kubectl get pods -l app.kubernetes.io/name=web --field-selector spec.nodeName="${CLUSTER}-worker" -o name 2>/dev/null | wc -l)
  [ "${ready:-0}" = "3" ] && [ "$on_dead" = "0" ] && break
  sleep 5
done
kubectl get pods -o wide

# Recovery: start the worker again; the node returns to Ready.
docker start "${CLUSTER}-worker" >/dev/null
kubectl wait --for=condition=Ready node --all --timeout=180s
kubectl get nodes
