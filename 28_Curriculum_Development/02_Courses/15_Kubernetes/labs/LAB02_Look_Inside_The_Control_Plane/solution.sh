#!/usr/bin/env bash
# C15-LAB02 reference solution: inspect the control plane, read etcd, stop and restore the scheduler, write the trace.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab02}"
CLUSTER=c15-lab02
CP="${CLUSTER}-control-plane"
[ -d "$WORK_DIR" ] && kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || bash "$HERE/setup.sh"

echo "--- static pod manifests on the control-plane node"
docker exec "$CP" ls /etc/kubernetes/manifests

echo "--- the API server container as the CRI runtime sees it"
docker exec "$CP" crictl ps --name kube-apiserver

echo "--- the Deployment as stored in etcd"
ETCD_POD="etcd-${CP}"
kubectl -n kube-system exec "$ETCD_POD" -- etcdctl \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key \
  get /registry/deployments/default/web --keys-only

echo "--- stop the scheduler by moving its static pod manifest away"
docker exec "$CP" mv /etc/kubernetes/manifests/kube-scheduler.yaml /etc/kubernetes/kube-scheduler.yaml.off
for _ in $(seq 1 30); do
  n=$(kubectl -n kube-system get pods -l component=kube-scheduler --no-headers 2>/dev/null | wc -l)
  [ "$n" = "0" ] && break
  sleep 2
done
kubectl scale deployment web --replicas=4
sleep 10
kubectl get pods -o wide | tee "$WORK_DIR/pending.txt"
kubectl get events --field-selector reason=FailedScheduling || true

echo "--- restore the scheduler"
docker exec "$CP" mv /etc/kubernetes/kube-scheduler.yaml.off /etc/kubernetes/manifests/kube-scheduler.yaml
kubectl -n kube-system wait --for=condition=Ready pod -l component=kube-scheduler --timeout=120s
wait_rollout default web 120s
kubectl get pods -o wide

cat > "$WORK_DIR/trace.md" <<'TRACE'
# Trace of a pod's creation

| Step | What happened | Component | API object or file involved | Evidence (command) |
|---|---|---|---|---|
| 1 | kubectl sent the Deployment to the API | kubectl and kube-apiserver | Deployment web | kubectl apply -v=6 |
| 2 | The API server authenticated, authorised, validated and stored it | kube-apiserver | etcd key /registry/deployments/default/web | etcdctl get /registry/deployments/default/web --keys-only |
| 3 | The Deployment controller created a ReplicaSet | kube-controller-manager | ReplicaSet web-xxxx | kubectl get rs |
| 4 | The ReplicaSet controller created Pod objects without a node | kube-controller-manager | Pod with empty spec.nodeName | kubectl get pods -o wide (NODE shows none while the scheduler is down) |
| 5 | The scheduler filtered and scored nodes and bound each pod to one | kube-scheduler | Binding; spec.nodeName set | kubectl get pods -o wide after the scheduler returns |
| 6 | The kubelet on that node saw a pod assigned to it | kubelet | Pod | kubectl describe pod (Events: Scheduled, Pulled, Created, Started) |
| 7 | The kubelet asked the runtime to pull and create the containers | containerd through the CRI | container and sandbox | docker exec c15-lab02-worker crictl ps |
| 8 | The kubelet reported status back to the API server | kubelet and kube-apiserver | Pod status | kubectl get pod -o yaml (status.phase Running) |
TRACE
echo "Solution applied."
