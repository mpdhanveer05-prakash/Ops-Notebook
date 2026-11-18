# C15-LAB35: Break the cluster – the control plane forgot everything

> Tier: `local-vm` · Cost: free · Time: 60 to 90 minutes · Lesson: [C15-L35](../../lessons/L35_Etcd_Backup_Restore_And_Control_Plane_Recovery.md)
> **Status:** draft. Requires a kubeadm single-node cluster (not kind) and root access to the control-plane node.

## Objective

On a kubeadm single-node cluster with Brewbase deployed, schedule hourly etcd snapshots, verify them, then trigger two failures: a corrupted API server manifest and a wiped `brewbase` namespace. Recover the control plane from the corrupted manifest using `crictl logs`, then restore etcd from the latest snapshot, and replay the GitOps state with Argo CD.

## Prerequisites

[C15-LAB34](../LAB34_Upgrade_The_Kubeadm_Cluster_With_Brewbase_Running/README.md): a kubeadm single-node cluster with Brewbase deployed as a Helm chart and Argo CD running. Root SSH access to the control-plane node is required.

## Environment

An Ubuntu 24.04 VM with kubeadm, kubelet, containerd, `etcdctl` (v3.5+), and `etcdutl` (v3.5+). Minimum 2 vCPU, 4 GB RAM, 20 GB disk.

## Parts

### Part 1: Set up etcd backup

```bash
sudo mkdir -p /backup
# Write the backup script (see exercises/L35_solution.md for the reference)
sudo bash ~/c15-lab35/etcd-backup.sh
# Verify: PASS output with key count
```

### Part 2: Fault 1 — corrupted API server manifest

A script introduces a syntax error into `/etc/kubernetes/manifests/kube-apiserver.yaml`. The API server pod disappears within 20 seconds.

```bash
sudo bash ~/c15-lab35/fault1.sh
# kubectl now fails:
kubectl get nodes  # times out or connection refused
```

**Diagnose:**
```bash
sudo crictl ps -a | grep kube-apiserver
sudo crictl logs <container-id>
# Error will name the corrupted field
```

**Fix:**
```bash
sudo cp ~/c15-lab35/kube-apiserver-backup.yaml /etc/kubernetes/manifests/kube-apiserver.yaml
# Wait 20 seconds
kubectl get nodes
```

### Part 3: Fault 2 — etcd data wiped, brewbase namespace gone

A second script wipes the brewbase namespace and simulates partial etcd corruption.

```bash
sudo bash ~/c15-lab35/fault2.sh
kubectl get pods -n brewbase  # Error from server: namespace not found
```

**Restore etcd:**
```bash
sudo bash ~/c15-lab35/restore.sh /backup/etcd-<latest>.db
kubectl get nodes
kubectl get pods -n brewbase
```

### Part 4: Replay GitOps changes

```bash
argocd app sync brewbase --server argocd.example.com
# Replays any manifests committed after the snapshot timestamp
```

## Validation

```bash
kubectl get nodes         # control-plane Ready
kubectl get pods -n brewbase  # all pods Running
helm list -n brewbase     # release deployed
```

## Cleanup

```bash
sudo bash ~/c15-lab35/cleanup.sh
```

## Honest status

Authored without a Linux VM with kubeadm. All commands are based on the official kubeadm etcd backup/restore documentation and the reference solution in `exercises/L35_solution.md`. **Not run end to end.**
