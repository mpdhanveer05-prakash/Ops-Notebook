#!/usr/bin/env bash
# C15-LAB34: upgrade ONE worker by one minor. Run ON THE WORKER; it needs an admin kubeconfig to drain itself.
# Copy /etc/kubernetes/admin.conf from cp1 to ~/admin.conf on the worker for the lab (delete it afterwards), or run the
# drain/uncordon lines yourself from cp1 instead.
# Usage: ./upgrade-worker.sh 1.37 1.37.1
set -euo pipefail
MINOR="${1:?usage: $0 MINOR PATCH}"; PATCH="${2:?usage: $0 MINOR PATCH}"
NODE="$(hostname)"
ADMIN="${ADMIN_KUBECONFIG:-$HOME/admin.conf}"
[ -f "$ADMIN" ] || { echo "admin kubeconfig not found at $ADMIN" >&2; exit 1; }
kubectl --kubeconfig "$ADMIN" drain "$NODE" --ignore-daemonsets --delete-emptydir-data --timeout=300s
sudo sed -i -E "s#/v1\.[0-9]+/deb/#/v${MINOR}/deb/#" /etc/apt/sources.list.d/kubernetes.list
sudo apt-get update -y
sudo apt-mark unhold kubeadm kubelet kubectl
sudo apt-get install -y "kubeadm=${PATCH}-*" "kubelet=${PATCH}-*" "kubectl=${PATCH}-*"
sudo apt-mark hold kubeadm kubelet kubectl
sudo kubeadm upgrade node
sudo systemctl daemon-reload
sudo systemctl restart kubelet
kubectl --kubeconfig "$ADMIN" uncordon "$NODE"
kubectl --kubeconfig "$ADMIN" get nodes
