---
id: C15-L35
course: C15
module: C15-M9
title: etcd backup, restore and control-plane recovery
level: advanced
type: hands-on
estimated_minutes: 150
prerequisites: [C15-L33]
environment: local-k8s
cost: "Free"
tools: ["kubectl 1.32+", "kind 0.27+"]
diagrams: []
labs: [C15-LAB35]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# etcd backup, restore and control-plane recovery

## 1. Lesson introduction

At 2:14 AM a runaway script drops the `brewbase` namespace. The engineers scramble. The last deploy was three hours ago. The question is: how much can be recovered, and how quickly?

That question is answered in advance by one decision: whether a scheduled etcd backup was running. Without it, the cluster state is gone. With it, the answer is "almost everything, in about fifteen minutes." This lesson is about building that fifteen-minute answer.

etcd is the only place Kubernetes stores its state. Every resource object you have ever created or modified is a key-value pair in etcd. When etcd is healthy, the control plane is healthy. When etcd is corrupted or lost, kubectl stops working, pods stop being scheduled, and existing pods continue running until their nodes lose contact with the control plane—after which they enter `NotReady` and workloads stop. The only recovery path is a snapshot restore.

This lesson teaches you to take, verify, and restore etcd snapshots on a kubeadm cluster, to recover from common control-plane failures (corrupted static pod manifest, lost data directory), and to understand what a snapshot covers versus what application-level backup tools like Velero cover.

**The problem this lesson solves:** not knowing what to do when the control plane goes dark.

## 2. Prerequisites

- [C15-L33](L33_Building_A_Cluster_With_Kubeadm.md): kubeadm cluster structure, static pods, and the etcd static pod manifest at `/etc/kubernetes/manifests/etcd.yaml`.

**Self-check:**

1. Where does kubeadm store static pod manifests? (`/etc/kubernetes/manifests/`)
2. What command shows logs from a static pod when the API server is not reachable? (`crictl logs <container-id>` or `journalctl -u kubelet`)
3. What is the difference between a PersistentVolume and a Kubernetes resource object? (A PV object is a Kubernetes resource stored in etcd. The data inside the volume—the bytes on the disk—is not stored in etcd.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Take and verify etcd snapshots with `etcdctl` and restore them with `etcdutl` on a kubeadm control plane.
2. Recover from control-plane failures: a corrupted static pod manifest and lost etcd data.
3. Distinguish cluster-state backup (etcd) from application backup (Velero, volume snapshots) and explain what each covers for Brewbase.

## 4. Conceptual explanation

### 4.1 What etcd holds and what it does not

etcd stores every Kubernetes API object: Pods, Deployments, Services, ConfigMaps, Secrets, RBAC rules, Custom Resources, and their entire history (via the resource version). When you run `kubectl get pod`, the API server queries etcd. When you run `kubectl apply`, the API server writes to etcd.

**etcd does not store:**

- The data inside PersistentVolumes (that is on the volume itself, managed by the storage system).
- Container images (those are in registries and on node disk caches).
- Application state that the app itself manages in a database or external store.
- Logs (those are on nodes or in a log aggregation system).

This distinction matters for recovery planning. Restoring etcd gets your Kubernetes objects back. It does not restore what was in a PostgreSQL database unless you also have a database backup.

| Backup type | Restores | Does not restore |
|---|---|---|
| etcd snapshot | All Kubernetes objects | Volume data, app state |
| Velero | Kubernetes objects + PVC snapshots (if configured) | App state not in PVs |
| Database dump | App state | Kubernetes objects |
| GitOps repo | Kubernetes manifests (declarative) | In-cluster mutations, Secrets |

### 4.2 etcdctl snapshot save

`etcdctl` is the etcd client CLI. On a kubeadm cluster, it is typically available as a binary inside the `etcd` container or installed on the control-plane node. All commands require TLS certificates.

```bash
# Default certificate paths on a kubeadm cluster
ETCDCTL_API=3 etcdctl snapshot save /backup/etcd-$(date +%Y%m%d-%H%M%S).db \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/peer.crt \
  --key=/etc/kubernetes/pki/etcd/peer.key
# Snapshot saved at /backup/etcd-20261118-030000.db
```

**Verify the snapshot immediately after taking it:**

```bash
etcdutl snapshot status /backup/etcd-20261118-030000.db --write-out=table
# +----------+----------+------------+------------+
# |   HASH   | REVISION | TOTAL KEYS | TOTAL SIZE |
# +----------+----------+------------+------------+
# | d3e56a2f |   184721 |       3842 |     7.5 MB |
# +----------+----------+------------+------------+
```

A zero revision or zero keys indicates a corrupt or empty snapshot. Always verify before moving the file off-node.

### 4.3 etcdutl snapshot restore

`etcdutl` is the offline tool for restoring snapshots. It does **not** contact a running etcd; it writes a new data directory from the snapshot. You then point the etcd static pod at the new directory.

```bash
# Restore to a new data directory
etcdutl snapshot restore /backup/etcd-20261118-030000.db \
  --data-dir=/var/lib/etcd-restore \
  --name=control-plane \
  --initial-cluster=control-plane=https://127.0.0.1:2380 \
  --initial-cluster-token=etcd-cluster-1 \
  --initial-advertise-peer-urls=https://127.0.0.1:2380
# 2026-11-18T03:00:00Z    info    "restored snapshot"
```

The `--name`, `--initial-cluster`, and `--initial-cluster-token` values must match what is in the existing etcd static pod manifest. After restore, update the manifest to point `--data-dir` at the new directory, then wait for the static pod to restart.

### 4.4 Control-plane failure modes

| Failure | Symptom | First diagnostic |
|---|---|---|
| Corrupted API server manifest | `kubectl` commands hang or fail; `kube-apiserver` pod missing | `crictl ps -a` on the control-plane node; check `/etc/kubernetes/manifests/kube-apiserver.yaml` |
| etcd data directory corrupted | API server starts but all requests fail with `etcdserver: request timed out` | `crictl logs <etcd-container>` |
| etcd data directory wiped | API server starts but returns empty responses; event log empty | `ls /var/lib/etcd`; restore from snapshot |
| kubelet not running | Nodes go NotReady; static pods don't restart | `systemctl status kubelet`; `journalctl -u kubelet -n 50` |
| Certificate expiry | `kubectl` returns `x509: certificate has expired` | `kubeadm certs check-expiration` |

**Static pod recovery pattern:**

1. Identify the broken manifest from `crictl logs`.
2. Fix or restore the manifest from a backup copy.
3. The kubelet automatically creates/recreates the static pod within 20 seconds.
4. Verify: `crictl ps` shows the container running; `kubectl get nodes` succeeds.

### 4.5 Scheduling and storing snapshots off-node

A snapshot stored only on the control-plane node is useless if the node is lost. Send snapshots off-node immediately.

**Cron job pattern on the node:**

```bash
# /etc/cron.d/etcd-backup (runs as root)
0 * * * * root /usr/local/bin/etcd-backup.sh
```

```bash
#!/bin/bash
# etcd-backup.sh
set -euo pipefail
BACKUP_FILE="/tmp/etcd-$(date +%Y%m%d-%H%M%S).db"
ETCDCTL_API=3 etcdctl snapshot save "$BACKUP_FILE" \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/peer.crt \
  --key=/etc/kubernetes/pki/etcd/peer.key
etcdutl snapshot status "$BACKUP_FILE" --write-out=json | grep -q '"totalKey"'
# Transfer off-node: s3, NFS mount, rsync, etc.
aws s3 cp "$BACKUP_FILE" "s3://backups/etcd/" --sse aws:kms
rm "$BACKUP_FILE"
```

**Encrypt backups at rest.** etcd snapshots contain all Secrets in plaintext unless encryption at rest is enabled on the API server. Encrypt the snapshot before storing it off-node.

### 4.6 Quorum loss and member replacement (overview)

A three-member etcd cluster requires two members (a majority) to be available for the cluster to accept writes (quorum). If two nodes fail simultaneously, the cluster becomes read-only. Recovery requires restoring from a snapshot on each member with consistent `--initial-cluster-token` and `--initial-cluster` flags, then bringing them up together. This is a complex procedure covered in the etcd operations guide; this lesson covers single-node (kubeadm) recovery.

### 4.7 GitOps as a recovery mechanism

A GitOps repository (Argo CD or Flux, from C15-L29–L30) stores the declarative desired state of all application manifests. If you lose etcd and restore from a snapshot, the snapshot may be hours old. GitOps reconciliation can re-apply everything that was in the repository since the snapshot, closing the gap.

**What GitOps restores:** manifests committed to the repository.
**What GitOps does not restore:** in-cluster mutations (kubectl edit, manual patches), Secrets managed outside the GitOps repo, PVC contents.

**Recommended combined strategy:**

1. Hourly etcd snapshots, retained for 24 hours, stored off-node.
2. GitOps for all application manifests; every change goes through a PR.
3. Database dumps (Velero or pg_dump CronJob) for persistent data.
4. Quarterly restore drills.

### Key terms

| Term | Definition |
|---|---|
| **etcd** | Distributed key-value store that holds all Kubernetes API objects |
| **etcdctl** | Online CLI client for etcd operations |
| **etcdutl** | Offline tool for snapshot verification and restore |
| **snapshot** | A point-in-time binary export of the entire etcd key space |
| **static pod** | Pod managed directly by the kubelet from a manifest file; not stored in etcd |
| **data directory** | Directory where etcd writes its WAL (write-ahead log) and SST files |
| **quorum** | Majority of etcd members needed to accept writes (2 of 3, 3 of 5) |
| **RPO** | Recovery Point Objective: maximum acceptable data loss (drives backup frequency) |
| **RTO** | Recovery Time Objective: maximum acceptable downtime (drives restore procedure speed) |

## 5. Architecture and working principles

```mermaid
%% C15-D27 Cluster state vs application data backup and restore paths
sequenceDiagram
    participant OPS as Operator
    participant NODE as Control-plane node
    participant ETCD as etcd process
    participant S3 as Off-node storage

    OPS->>NODE: cron: etcd-backup.sh (hourly)
    NODE->>ETCD: etcdctl snapshot save
    ETCD-->>NODE: snapshot.db
    NODE->>NODE: etcdutl snapshot status (verify)
    NODE->>S3: aws s3 cp (encrypt+transfer)

    Note over NODE: Fault: data dir wiped

    OPS->>S3: download latest snapshot
    OPS->>NODE: etcdutl snapshot restore --data-dir /var/lib/etcd-restore
    OPS->>NODE: edit /etc/kubernetes/manifests/etcd.yaml (update --data-dir)
    NODE->>ETCD: kubelet restarts etcd (new data dir)
    OPS->>NODE: kubectl get nodes (verify control plane)
```

## 6. Real-world engineering examples

**Example 1 – Namespace deletion recovery:**

A developer runs `kubectl delete namespace production` by mistake while targeting a staging cluster. With an hourly etcd backup, the latest snapshot is at most 59 minutes old. The restore procedure:

1. Stop the API server (move its static pod manifest out of `/etc/kubernetes/manifests/`).
2. Restore the snapshot to a new data directory.
3. Update the etcd manifest `--data-dir` and restore the API server manifest.
4. Apply GitOps reconciliation to replay any changes after the snapshot.

Total RTO: approximately 15–20 minutes. RPO: up to 59 minutes (last backup cycle).

**Example 2 – Control-plane node OS corruption:**

A failed kernel update bricks the control-plane node. With a snapshot stored in S3, you provision a new node, install kubeadm, restore etcd from S3, regenerate certificates with `kubeadm init phase certs`, and restore kubeconfig files. Worker nodes reconnect automatically.

## 7. Technical demonstration

**Take a snapshot from inside the etcd container:**

```bash
# Get the etcd container ID
ETCD_CONTAINER=$(crictl ps --name etcd -q)

# Run etcdctl inside it
crictl exec "$ETCD_CONTAINER" sh -c \
  "ETCDCTL_API=3 etcdctl snapshot save /tmp/snap.db \
   --endpoints=https://127.0.0.1:2379 \
   --cacert=/etc/kubernetes/pki/etcd/ca.crt \
   --cert=/etc/kubernetes/pki/etcd/peer.crt \
   --key=/etc/kubernetes/pki/etcd/peer.key"
# Snapshot saved at /tmp/snap.db

# Copy it out
crictl exec "$ETCD_CONTAINER" cat /tmp/snap.db > /backup/snap.db
```

**Verify the snapshot:**

```bash
etcdutl snapshot status /backup/snap.db --write-out=table
```

**Simulate data loss and restore:**

```bash
# Stop the API server (move its manifest)
mv /etc/kubernetes/manifests/kube-apiserver.yaml /tmp/kube-apiserver.yaml

# Stop etcd
mv /etc/kubernetes/manifests/etcd.yaml /tmp/etcd.yaml

# Wipe the data directory (simulating corruption)
rm -rf /var/lib/etcd

# Restore
etcdutl snapshot restore /backup/snap.db \
  --data-dir=/var/lib/etcd \
  --name=control-plane \
  --initial-cluster="control-plane=https://127.0.0.1:2380" \
  --initial-cluster-token=etcd-cluster-1 \
  --initial-advertise-peer-urls=https://127.0.0.1:2380

# Restore manifests
mv /tmp/etcd.yaml /etc/kubernetes/manifests/etcd.yaml
mv /tmp/kube-apiserver.yaml /etc/kubernetes/manifests/kube-apiserver.yaml

# Wait and verify
sleep 30
kubectl get nodes
```

## 8. Hands-on lab

**C15-LAB35: Break the cluster – the control plane forgot everything**

On a kubeadm cluster, you schedule hourly etcd snapshots, verify them, then trigger two failures:

1. A fault script corrupts the API server manifest.
2. A second fault script wipes the `brewbase` namespace entirely.

You recover the control plane from the corrupted manifest using `crictl logs`, restore etcd from the latest snapshot, then run GitOps reconciliation (Argo CD sync) to replay changes after the snapshot timestamp.

**Success criteria:** `kubectl get pods -n brewbase` shows all Brewbase pods running, and you can explain the gap between the snapshot time and the current state.

See [labs/LAB35_Break_The_Cluster_The_Control_Plane_Forgot_Everything/README.md](../labs/LAB35_Break_The_Cluster_The_Control_Plane_Forgot_Everything/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Snapshot is 0 bytes or 0 keys | etcd endpoint unreachable or wrong cert paths | Verify certs with `openssl verify`; check endpoint with `etcdctl endpoint health` |
| Restore succeeds but API server won't start | `--data-dir` in etcd manifest not updated | Edit `/etc/kubernetes/manifests/etcd.yaml`, change `--data-dir` to restored path |
| API server starts but `kubectl` returns stale data | Old data dir still used by mistake | Confirm etcd is using the restored data dir: `crictl inspect <etcd-container> \| grep data-dir` |
| `etcdutl` not found | Only `etcdctl` is installed | Install etcdutl: download from etcd releases matching the cluster's etcd version |
| Restore from wrong snapshot overwrites newer data | Multiple snapshots, wrong filename chosen | Always sort by timestamp and use the most recent verified snapshot for RPO-minimising restores |
| Node goes NotReady after restore | kubelet lost its node lease (expected; it re-registers) | Wait 2–3 minutes; nodes re-register without intervention |

## 10. Best practices

1. **Schedule hourly etcd backups** as a minimum; adjust to match your RPO.
2. **Verify every snapshot immediately** with `etcdutl snapshot status`; a corrupt snapshot is worse than no snapshot (you waste time on a restore that fails).
3. **Store snapshots off the control-plane node**, encrypted, with at least 24 hours of retention.
4. **Practice the restore procedure quarterly** on a disposable cluster, not for the first time during an outage.
5. **Enable encryption at rest** (`EncryptionConfiguration` on the API server) to protect Secret values in snapshots.
6. **Combine etcd backups with GitOps.** GitOps handles the declarative gap; etcd handles objects not in git (in-cluster mutations, dynamically created resources).
7. **Document your exact restore commands** (certificate paths, cluster token, member URLs) in a runbook stored outside the cluster. When the cluster is down, you cannot `kubectl get` the runbook.
8. **Never restore to the existing data directory path without first stopping etcd.** Restoring while etcd is running causes corruption.

## 11. Knowledge check

1. You run `etcdctl snapshot save` and get a file of 0 bytes. What is the most likely cause? (The etcd endpoint was not reachable, or the TLS certificates were incorrect. The command exited non-zero but you did not check the return code.)

2. After restoring a snapshot, you notice the last 90 minutes of changes are missing. What is your recovery path? (Use GitOps to reconcile the repository state, which covers manifests committed in the last 90 minutes. Any in-cluster manual changes in that window are lost.)

3. What does `etcdctl` do that `etcdutl` does not? (`etcdctl` communicates with a live etcd cluster (get, put, watch, snapshot save). `etcdutl` works offline on snapshot files (restore, verify, defragment).)

4. A three-node etcd cluster loses two members simultaneously. What is the state of the cluster? (Quorum is lost. The cluster refuses write operations. It may still serve stale reads. Recovery requires restoring all three members from a snapshot with matching cluster token and peer URLs.)

5. You move `/etc/kubernetes/manifests/kube-apiserver.yaml` to `/tmp/`. What happens within 20 seconds? (The kubelet detects the manifest is gone and stops the `kube-apiserver` static pod. `kubectl` commands stop working.)

6. How do you determine the correct `--initial-cluster` value to use in `etcdutl snapshot restore`? (Read it from the existing etcd static pod manifest: `grep initial-cluster /etc/kubernetes/manifests/etcd.yaml`.)

7. A Velero backup was taken at the same time as an etcd snapshot. How do they complement each other? (The etcd snapshot restores Kubernetes objects (Deployments, Services, etc.). Velero restores PVC contents (application data). Together they provide full application recovery.)

## 12. Practical assignment

On a kubeadm cluster (single-node is acceptable):

1. Write a backup script that takes an etcd snapshot, verifies it with `etcdutl snapshot status`, and prints `PASS` or `FAIL`. Run it manually.
2. Test the restore procedure: corrupt the etcd data directory (rename it), restore from your snapshot, verify the control plane comes back.
3. Write a one-page runbook for Brewbase that covers: backup schedule, snapshot storage location, restore steps (numbered, with exact commands), and what GitOps reconciliation step follows the restore. The runbook must be stored in the GitOps repository, not on the cluster.

## 13. Lesson summary

etcd stores all Kubernetes API objects; losing it means losing the cluster's desired state. `etcdctl snapshot save` creates a point-in-time snapshot; `etcdutl snapshot restore` writes a new data directory from it. Restore on a kubeadm cluster requires stopping etcd, running restore, updating the static pod manifest to point at the new data directory, and restarting. Snapshots must be verified immediately, stored off-node, and encrypted. GitOps complements etcd backups by replaying declarative changes after the snapshot timestamp. Practice the restore procedure before you need it; the first restore should never happen during an outage.

## 14. Further learning

- etcd documentation: [Disaster Recovery](https://etcd.io/docs/v3.5/op-guide/recovery/)
- Kubernetes documentation: [Operating etcd clusters for Kubernetes](https://kubernetes.io/docs/tasks/administer-cluster/configure-upgrade-etcd/)
- [Velero backup and restore](https://velero.io/docs/)
- Next lesson: [C15-L36 – Managed Kubernetes compared: EKS, AKS and GKE](L36_Managed_Kubernetes_Compared_EKS_AKS_And_GKE.md)
