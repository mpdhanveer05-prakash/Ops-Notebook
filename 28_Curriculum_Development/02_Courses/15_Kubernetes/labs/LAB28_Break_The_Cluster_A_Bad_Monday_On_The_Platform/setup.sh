#!/usr/bin/env bash
# C15-LAB28 setup (BROKEN START): three-node kind cluster, a healthy small platform, then five injected faults.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab28}"
ensure_tools
mkdir -p "$LAB_DIR"
cluster_up c15-lab28 "$HERE/files/kind-config.yaml"

kubectl label --overwrite node c15-lab28-worker lab28/anchor=true
kubectl apply -f "$HERE/files/stack.yaml"
kubectl -n brewbase rollout status deploy/orders-api --timeout=240s
kubectl -n brewbase rollout status deploy/client --timeout=240s
kubectl -n kube-system rollout status deploy/coredns --timeout=240s

echo "== injecting five faults"
kubectl apply -f "$HERE/files/coredns-bad.yaml"                                  # 1 broken Corefile
kubectl -n kube-system scale deploy coredns --replicas=0                          # 1 and scaled to zero
kubectl apply -f "$HERE/files/webhook.yaml"                                       # 2 webhook with failurePolicy Fail and no backend
kubectl -n brewbase delete rolebinding ci-deployer                                # 4 lost RoleBinding
docker exec c15-lab28-worker2 systemctl stop kubelet                              # 3 kubelet stopped on worker2
kubectl -n brewbase rollout restart deploy/client || true                         # new client Pods will now be rejected by the webhook
[ -f "$LAB_DIR/postmortem.md" ] || printf '# Postmortem draft\n\n## Summary\n\n## Impact\n\n## Timeline\n\n## Root causes\n\n## What went well and badly\n\n## Action items\n\n' > "$LAB_DIR/postmortem.md"
echo "Setup complete. It is Monday morning and the platform is unhealthy. Write your notes in $LAB_DIR/postmortem.md"
echo "Start with: kubectl get nodes; kubectl get pods -A"
