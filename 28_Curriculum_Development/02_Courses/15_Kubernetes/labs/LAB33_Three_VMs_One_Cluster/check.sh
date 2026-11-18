#!/usr/bin/env bash
# C15-LAB33 check (run on cp1 or any machine whose kubectl points at the cluster): nodes Ready and four smoke tests.
# Needs at least two schedulable nodes for the cross-node test. Creates and removes namespace c15-smoke.
set -uo pipefail
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
NS=c15-smoke
cleanup() { kubectl delete namespace "$NS" --ignore-not-found --wait=false >/dev/null 2>&1; kubectl delete pv c15-smoke-pv --ignore-not-found >/dev/null 2>&1; }
trap cleanup EXIT

total="$(kubectl get nodes --no-headers 2>/dev/null | wc -l)"
notready="$(kubectl get nodes --no-headers 2>/dev/null | awk '$2 != "Ready" {print $1}' | tr '\n' ' ')"
if [ "$total" -ge 3 ] && [ -z "$notready" ]; then pass "$total nodes, all Ready"; else fail "nodes: $total total, not Ready: ${notready:-none} (want at least 3, all Ready)"; fi
vers="$(kubectl get nodes -o jsonpath='{range .items[*]}{.status.nodeInfo.kubeletVersion}{"\n"}{end}' | sort -u | tr '\n' ' ')"
echo "INFO kubelet versions: $vers"

kubectl delete namespace "$NS" --ignore-not-found >/dev/null 2>&1
kubectl create namespace "$NS" >/dev/null 2>&1

# Two pods pinned to two different nodes
mapfile -t NODES < <(kubectl get nodes --no-headers -o custom-columns=NAME:.metadata.name | grep -v control-plane || true)
mapfile -t WORKERS < <(kubectl get nodes -l '!node-role.kubernetes.io/control-plane' -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}')
if [ "${#WORKERS[@]}" -ge 2 ]; then
  A="${WORKERS[0]}"; B="${WORKERS[1]}"
  for pair in "srv-a $A" "srv-b $B"; do
    set -- $pair
    kubectl -n "$NS" run "$1" --image=nginxinc/nginx-unprivileged:1.27-alpine --overrides="{\"spec\":{\"nodeName\":\"$2\"}}" >/dev/null 2>&1
  done
  kubectl -n "$NS" wait --for=condition=Ready pod/srv-a pod/srv-b --timeout=180s >/dev/null 2>&1
  IPB="$(kubectl -n "$NS" get pod srv-b -o jsonpath='{.status.podIP}' 2>/dev/null)"
  if kubectl -n "$NS" exec srv-a -- wget -qO- -T 5 "http://$IPB:8080" >/dev/null 2>&1; then pass "cross-node pod traffic ($A to $B via pod IP)"; else fail "pod on $A cannot reach pod on $B at $IPB"; fi
else
  fail "need two worker nodes for the cross-node test"
fi

# DNS and Service
kubectl -n "$NS" create deployment web --image=nginxinc/nginx-unprivileged:1.27-alpine --replicas=2 >/dev/null 2>&1
kubectl -n "$NS" expose deployment web --port=80 --target-port=8080 >/dev/null 2>&1
kubectl -n "$NS" rollout status deployment/web --timeout=180s >/dev/null 2>&1
if kubectl -n "$NS" run dnstest --image=busybox:1.37 --restart=Never --rm -i --command -- nslookup kubernetes.default.svc.cluster.local >/dev/null 2>&1; then pass "cluster DNS resolves kubernetes.default"; else fail "cluster DNS lookup failed"; fi
if kubectl -n "$NS" run svctest --image=busybox:1.37 --restart=Never --rm -i --command -- wget -qO- -T 5 http://web.c15-smoke.svc.cluster.local >/dev/null 2>&1; then pass "Service web answers through its ClusterIP name"; else fail "Service web did not answer"; fi

# Storage: a static hostPath PV (a fresh kubeadm cluster has no provisioner)
cat <<EOF | kubectl apply -f - >/dev/null 2>&1
apiVersion: v1
kind: PersistentVolume
metadata: {name: c15-smoke-pv}
spec:
  capacity: {storage: 100Mi}
  accessModes: [ReadWriteOnce]
  storageClassName: smoke
  persistentVolumeReclaimPolicy: Delete
  hostPath: {path: /tmp/c15-smoke-pv, type: DirectoryOrCreate}
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: data, namespace: $NS}
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: smoke
  resources: {requests: {storage: 50Mi}}
---
apiVersion: v1
kind: Pod
metadata: {name: writer, namespace: $NS}
spec:
  restartPolicy: Never
  containers:
    - name: w
      image: busybox:1.37
      command: ["sh", "-c", "echo ok > /data/probe && cat /data/probe"]
      volumeMounts: [{name: d, mountPath: /data}]
  volumes: [{name: d, persistentVolumeClaim: {claimName: data}}]
EOF
end=$((SECONDS + 120))
until [ "$(kubectl -n "$NS" get pod writer -o jsonpath='{.status.phase}' 2>/dev/null)" = "Succeeded" ] || [ "$SECONDS" -ge "$end" ]; do sleep 3; done
if [ "$(kubectl -n "$NS" get pvc data -o jsonpath='{.status.phase}' 2>/dev/null)" = "Bound" ] && [ "$(kubectl -n "$NS" get pod writer -o jsonpath='{.status.phase}' 2>/dev/null)" = "Succeeded" ]; then
  pass "PVC bound and a pod wrote to it"
else fail "PVC/pod storage test failed"; fi

if [ "$FAILS" -eq 0 ]; then echo "All checks passed."; exit 0; fi
echo "$FAILS check(s) failed."; exit 1
