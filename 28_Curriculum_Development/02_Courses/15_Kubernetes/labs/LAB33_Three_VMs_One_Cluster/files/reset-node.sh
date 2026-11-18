#!/usr/bin/env bash
# C15-LAB33: return a node to a pre-kubeadm state (keeps containerd and the packages).
set -uo pipefail
sudo kubeadm reset -f
sudo rm -rf /etc/cni/net.d "$HOME/.kube"
# kube-proxy and the CNI leave packet-filter rules behind
sudo iptables -F 2>/dev/null || true
sudo iptables -t nat -F 2>/dev/null || true
sudo nft flush ruleset 2>/dev/null || true
sudo systemctl restart containerd
echo "Node reset. Run 'kubeadm init' or 'kubeadm join' again."
