#!/usr/bin/env bash
# C15-LAB34: upgrade the FIRST control-plane node by one minor. Run on cp1 as a sudo user.
# Usage: ./upgrade-control-plane.sh 1.37 1.37.1     (minor, exact patch; check `apt-cache madison kubeadm` for the patch)
set -euo pipefail
MINOR="${1:?usage: $0 MINOR PATCH}"; PATCH="${2:?usage: $0 MINOR PATCH}"
NODE="$(hostname)"
sudo sed -i -E "s#/v1\.[0-9]+/deb/#/v${MINOR}/deb/#" /etc/apt/sources.list.d/kubernetes.list
sudo apt-get update -y
apt-cache madison kubeadm | head -n 3
sudo apt-mark unhold kubeadm
sudo apt-get install -y "kubeadm=${PATCH}-*"
sudo apt-mark hold kubeadm
kubeadm version -o short
sudo kubeadm upgrade plan
sudo kubeadm upgrade apply "v${PATCH}" -y
kubectl drain "$NODE" --ignore-daemonsets --delete-emptydir-data
sudo apt-mark unhold kubelet kubectl
sudo apt-get install -y "kubelet=${PATCH}-*" "kubectl=${PATCH}-*"
sudo apt-mark hold kubelet kubectl
sudo systemctl daemon-reload
sudo systemctl restart kubelet
kubectl uncordon "$NODE"
kubectl get nodes
