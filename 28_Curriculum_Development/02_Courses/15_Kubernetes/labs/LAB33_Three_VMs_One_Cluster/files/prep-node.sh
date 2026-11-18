#!/usr/bin/env bash
# C15-LAB33: prepare one Ubuntu Server 24.04 VM for Kubernetes (run on EVERY node, as a user with sudo).
# Idempotent. Installs containerd 2.x (containerd.io from Docker's apt repository) and kubeadm/kubelet/kubectl from pkgs.k8s.io.
# Usage: K8S_MINOR=1.36 ./prep-node.sh
set -euo pipefail
K8S_MINOR="${K8S_MINOR:-1.36}"

echo "== identity (must be unique per node)"
echo "hostname: $(hostname)"; echo "product_uuid: $(sudo cat /sys/class/dmi/id/product_uuid)"; ip -brief link | sed 's/^/  /'

echo "== cgroup v2"
[ "$(stat -fc %T /sys/fs/cgroup)" = "cgroup2fs" ] || { echo "this node is not on cgroup v2" >&2; exit 1; }

echo "== swap off"
sudo swapoff -a
sudo sed -i -E '/\sswap\s/ s/^([^#])/#\1/' /etc/fstab

echo "== kernel modules and sysctls"
printf 'overlay\nbr_netfilter\n' | sudo tee /etc/modules-load.d/k8s.conf >/dev/null
sudo modprobe overlay
sudo modprobe br_netfilter
printf 'net.bridge.bridge-nf-call-iptables = 1\nnet.bridge.bridge-nf-call-ip6tables = 1\nnet.ipv4.ip_forward = 1\n' \
  | sudo tee /etc/sysctl.d/k8s.conf >/dev/null
sudo sysctl --system >/dev/null

echo "== time sync"
timedatectl show -p NTPSynchronized --value | grep -qx yes || echo "WARNING: clock is not NTP-synchronised"

echo "== containerd 2.x"
sudo apt-get update -y
sudo apt-get install -y ca-certificates curl gpg
sudo install -m 0755 -d /etc/apt/keyrings
if [ ! -f /etc/apt/keyrings/docker.asc ]; then
  sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
fi
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
sudo apt-get update -y
sudo apt-get install -y containerd.io
sudo mkdir -p /etc/containerd
containerd config default | sudo tee /etc/containerd/config.toml >/dev/null
sudo sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
grep -q 'SystemdCgroup = true' /etc/containerd/config.toml || { echo "SystemdCgroup not set" >&2; exit 1; }
sudo systemctl enable containerd
sudo systemctl restart containerd
containerd --version

echo "== Kubernetes ${K8S_MINOR} packages from pkgs.k8s.io"
sudo mkdir -p -m 755 /etc/apt/keyrings
curl -fsSL "https://pkgs.k8s.io/core:/stable:/v${K8S_MINOR}/deb/Release.key" \
  | sudo gpg --dearmor --yes -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
echo "deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v${K8S_MINOR}/deb/ /" \
  | sudo tee /etc/apt/sources.list.d/kubernetes.list >/dev/null
sudo apt-get update -y
sudo apt-get install -y kubelet kubeadm kubectl
sudo apt-mark hold kubelet kubeadm kubectl
sudo systemctl enable kubelet

printf 'runtime-endpoint: unix:///run/containerd/containerd.sock\n' | sudo tee /etc/crictl.yaml >/dev/null
echo "== versions (record these in VERSIONS.md)"
kubeadm version -o short; kubelet --version; kubectl version --client; runc --version | head -n1
echo "Check the sandbox image kubeadm expects: kubeadm config images list | grep pause"
echo "Node is prepared."
