---
id: C15-L15
course: C15
module: C15-M4
title: Stateful failure modes - diagnosing storage and protecting data
level: advanced
type: hands-on
estimated_minutes: 120
prerequisites: [C15-L14]
environment: local-k8s
cost: "Free. A single-node kind cluster; the setup script seeds the failures. No object store is needed (Velero is covered as a concept)."
tools: ["kind v0.33.0", "kubectl", "pg_dump and pg_restore inside the PostgreSQL pod", "kubectl describe and events"]
diagrams: []
labs: [C15-LAB15]
deprecations: [DEP-55]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Stateful failure modes - diagnosing storage and protecting data

## 1. Lesson introduction

After a night of cluster maintenance, the Brewbase database does not come back. The PostgreSQL pod is `Pending`. Someone suggests deleting the PVC "to let it recreate", and a quiet voice in the room asks the question that matters: *what is on that volume, and is there another copy?*

Stateful failures are different from stateless ones in one way that changes how you work: **a mistake can destroy data, and the obvious fix often does**. A Deployment that will not start can be deleted and recreated for free. A claim that will not bind, if "fixed" by letting the cluster provision a fresh empty volume, produces a healthy-looking database with no orders in it. So the discipline of this lesson is diagnose first, change the least, and always know what your recovery point is.

You learn the common storage failure fingerprints (claims stuck Pending, pods stuck `ContainerCreating` on volume attach, permission denied, full volumes, objects stuck Terminating), then the other half of the job: protecting data with backups you have restored at least once, expressed in RPO and RTO. Velero is introduced as the Kubernetes backup tool; because the lab needs no object store (MinIO's community edition is archived, DEP-55), you practise the principle with `pg_dump`, namespace deletion and restore.

**The problem this lesson solves:** recovering stateful workloads without losing data, and having a backup you trust before the incident, not after.

## 2. Prerequisites

- [C15-L14](L14_StatefulSets_Databases_And_Operators.md): StatefulSets, volumeClaimTemplates and operators.
- [C15-L13](L13_Volumes_PersistentVolumes_And_StorageClasses.md): PVC lifecycle, StorageClass, reclaim policy, `fsGroup`.
- [C15-L12](L12_Troubleshooting_Service_And_Gateway_Traffic.md): the habit of reading status and events first.

**Self-check:**

1. What is the PV status after you delete a PVC whose PV has `reclaimPolicy: Retain`? (`Released`, data kept.)
2. What does `fsGroup` do? (Makes the volume group-owned by that group so a non-root container can write.)
3. What is the difference between RPO and RTO? (How much data may be lost versus how long recovery may take.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose PVCs stuck Pending, pods stuck `ContainerCreating` on volume attach, permission errors and full volumes.
2. Back up and restore a namespace's objects and volumes and verify the restore.
3. Design a backup schedule for Brewbase data that states RPO and RTO.

## 4. Conceptual explanation

### 4.1 The method: read, then change the least

For any stateful fault, collect before you act:

```bash
kubectl -n brewbase get pods,pvc
kubectl get pv
kubectl -n brewbase describe pod <pod>      # Events at the bottom
kubectl -n brewbase describe pvc <claim>    # Events: why not bound
kubectl get events -A --sort-by=.lastTimestamp | tail -30
kubectl get storageclass
```

Then ask three questions in order: **Where is the data right now** (which PV, which node, which state)? **What is the smallest change that reconnects the workload to that data?** **What will I do if that change is wrong?** Before any step that could delete or reformat storage, protect the data: set `persistentVolumeReclaimPolicy: Retain` on the PV (`kubectl patch pv <pv> -p '{"spec":{"persistentVolumeReclaimPolicy":"Retain"}}'`) and, if possible, copy it.

### 4.2 PVC stuck Pending

A claim is Pending until a PV is bound. `kubectl describe pvc` gives the reason in its events. The common ones:

| Event or symptom | Cause | Fix |
|---|---|---|
| "no persistent volumes available for this claim and no storage class is set" | The claim names no class and the cluster has **no default StorageClass** | Name a class on the claim, or mark one default (understand first whether you want a *new* volume) |
| `storageclass.storage.k8s.io "x" not found` | **Wrong class name** (typo, a class that existed in another cluster) | Correct the name. A claim's `storageClassName` is immutable: delete and recreate the claim (only if it holds no data) |
| "waiting for first consumer to be created before binding" | `WaitForFirstConsumer` and no pod yet: **normal** | Create the consuming pod; if the pod exists but does not schedule, look at the pod |
| Pod `Pending`: "volume node affinity conflict" | **Zone mismatch**: volume exists in a zone the pod cannot use | Allow scheduling in the volume's zone, or recreate the volume with `WaitForFirstConsumer` |
| "failed to provision volume ... driver ... not found" | The CSI driver is not installed or not registered | Install or repair the driver; `kubectl get csidrivers csinodes` |
| `exceeded quota` | ResourceQuota on storage requests | Raise the quota or reduce the request (C15-L37) |
| Static PV not chosen | Size, access mode, class or `volumeMode` does not match; PV still has a stale `claimRef` | Compare PV and PVC specs; clear `claimRef` of a Released PV you want to reuse |

**The data-loss trap.** If a database claim is Pending and you "fix" it by making the cluster provision a **new** volume, the pod starts, initialises an empty database and reports healthy. The original volume still exists (a Retained PV, or an Available PV in another state) but is not mounted. Before you fix a Pending database claim, answer: *is there an existing PV that holds the data?* (`kubectl get pv`: look for `Released` or `Available` volumes with a matching size and class, and check `claimRef`.) If yes, bind to it deliberately: clear its stale `claimRef` and create the PVC with `volumeName` set to it. A StatefulSet adopts an existing PVC with the expected name (`data-postgres-0`).

### 4.3 Pod stuck ContainerCreating on a volume

The pod is scheduled, the PVC is bound, but the container does not start. The events say what failed:

| Event | Meaning | Action |
|---|---|---|
| `Multi-Attach error for volume ... Volume is already exclusively attached to one node` | An RWO block volume is still attached to another node (the old pod's node died, or the previous pod has not finished terminating) | Wait for the old pod to terminate and the volume to detach; if the old node is gone, confirm that, delete the old pod, and the stale `VolumeAttachment` |
| `AttachVolume.Attach failed` / `FailedAttachVolume` | The controller/CSI attacher could not attach (cloud API error, quota, wrong zone) | `kubectl get volumeattachments`; attacher and driver logs |
| `MountVolume.MountDevice failed` / `FailedMount` | Node plugin could not stage or mount (missing filesystem, driver down on that node, bad parameters) | Node plugin pod logs; `kubectl get csinodes` |
| `Unable to attach or mount volumes: timed out waiting for the condition` | Generic: one of the above, slowly | Read earlier events on the same pod |
| `configmap/secret ... not found` | A configMap or secret volume references a missing object | Create it or fix the name |

**VolumeAttachment objects** (`kubectl get volumeattachments`) record "volume X attached to node Y". After a node loss, a stale object keeps a volume attached to a dead node, which is why the Multi-Attach error lasts until the attach/detach controller times out (about six minutes by default) or you remove the stale pod and attachment. Never force-detach while there is any chance that the old node is still writing (C15-L14, section 5.2).

### 4.4 Permission denied on mounts

A non-root container that cannot write its volume fails at start with `permission denied`, `could not create directory`, or an application-specific message. Check in this order: **who am I** (`kubectl exec <pod> -- id`, or `securityContext.runAsUser`), **who owns the mount** (`kubectl exec <pod> -- ls -ldn /data`), and **what does the pod ask for** (`fsGroup`, `fsGroupChangePolicy`). Fixes, from least to most invasive:

1. Add `fsGroup: <gid>` (and `runAsGroup`) to the pod `securityContext` so the kubelet makes the volume group-accessible. For Secret and ConfigMap volumes, also check `defaultMode`: a Secret file with mode `0400` is readable only by its owner (root), so a non-root container needs `fsGroup` plus a group-readable mode such as `0440`.
2. Use `fsGroupChangePolicy: OnRootMismatch` on large volumes to avoid slow recursive ownership changes.
3. For an existing data volume whose files have the wrong owner, fix the ownership once, with an init container or a one-off Job that runs as root (`chown -R`), not by running the application as root forever.

Avoid the shortcuts: `chmod 777` on a data directory, `privileged: true`, or `runAsUser: 0` remove the protection that made you notice the problem. The restricted Pod Security profile (C15-L21) requires non-root, so these faults will come up.

### 4.5 Full volumes

Two different things fill up:

- **A persistent volume** (the database's disk). Symptoms: `No space left on device` in application logs, a database that goes read-only or crashes. Detect with `kubectl exec <pod> -- df -h /data`, and the kubelet's volume metrics: `kubelet_volume_stats_used_bytes` and `kubelet_volume_stats_capacity_bytes` (via Prometheus, C15-L26) support the alert "volume more than 85% full". Fix: expand the PVC if the class allows (C15-L13), delete data you can, and add an alert. Local-path volumes on kind do not enforce a capacity, so a full-disk fault there is the node's disk.
- **Ephemeral storage**: `emptyDir` (disk or tmpfs), container logs and the writable layer. A `sizeLimit` on an `emptyDir` causes **eviction** of the pod when exceeded; a tmpfs `emptyDir` (`medium: Memory`) has a hard size and returns `No space left on device`. Check `df -h` inside the container and `kubectl describe pod` for `Evicted` and `ephemeral-storage` messages. Set `resources.requests/limits.ephemeral-storage` and size scratch volumes for the real workload.

### 4.6 Finalizers: objects stuck in Terminating

A **finalizer** is a marker in `metadata.finalizers` that tells Kubernetes "do not remove this object until a controller has cleaned up". Deleting such an object sets `deletionTimestamp` and leaves it `Terminating` until the controller removes its finalizer. Storage uses them to protect you:

- `kubernetes.io/pvc-protection`: a PVC that a pod still uses will not be deleted; it stays `Terminating` until the last pod using it is gone. The fix is to remove the pod (or scale the StatefulSet down), **not** the finalizer.
- `kubernetes.io/pv-protection`: a PV bound to a claim stays until the claim is gone.
- Driver or operator finalizers (for example external-provisioner's `external-provisioner.volume.kubernetes.io/finalizer`) wait for the backend volume to be deleted.

Find the cause first: `kubectl get pvc <c> -o jsonpath='{.metadata.finalizers}'`, then `kubectl describe` and look for pods that mount it (`kubectl get pods -A -o json | grep <claim>`). Only if the controller that owns the finalizer is gone for good (an uninstalled operator, a removed driver) do you remove it with `kubectl patch ... --type=merge -p '{"metadata":{"finalizers":null}}'`, and knowing that this can orphan the real storage behind it. Removing finalizers to "make the error go away" is how disks and cloud volumes get leaked or deleted unexpectedly.

### 4.7 Backups: what has to be saved

A namespace has two kinds of things to protect, and they need different tools:

- **Objects** (Deployments, Services, ConfigMaps, Secrets, PVC definitions, CRs). If you use GitOps (C15-L29/L30) or keep manifests and charts in Git, the desired state is already backed up, except **Secrets** and anything created by hand. Backing up objects from the live API also captures what is *actually* there.
- **Data** (the contents of persistent volumes, and the databases on them). This is the irreplaceable part.

**Velero** is the common Kubernetes-level tool for both. Its concepts:

| Concept | Meaning |
|---|---|
| `Backup` | A request to save selected objects (by namespace, label, resource type) and, optionally, their volumes, as a backup in storage |
| `Restore` | A request to recreate objects (and volumes) from a Backup, possibly into another namespace or cluster |
| `Schedule` | A cron-like template that creates Backups regularly, with a TTL after which old backups expire |
| `BackupStorageLocation` | Where backup data lives: an **object store** bucket (S3-compatible, Azure Blob, Google Cloud Storage) |
| `VolumeSnapshotLocation` | Where cloud-provider volume snapshots go, for snapshot-based backups |

Two ways to capture **volume data**:

- **File-system backup** (Velero's node agent, built on Kopia): reads the volume's files through the mounted filesystem and uploads them to the object store. Works with any volume type, including local ones, but copies data **live**, so a running database is **not application-consistent** unless you use hooks to quiesce it or run a dump first.
- **CSI snapshots** (with data movement): Velero asks the CSI driver for a snapshot (C15-L13) and either keeps it in the storage system or copies it to the object store. Faster and more consistent at the volume level (still crash-consistent), but needs a CSI driver that supports snapshots, and without data movement the backup lives in the same storage system as the volume.

**Database-aware backups are better for databases.** A database-native tool (`pg_dump` for logical dumps, or continuous WAL archiving with base backups as CloudNativePG does) gives a consistent backup and, with WAL archiving, point-in-time recovery. A common pattern is: Velero for objects and non-database volumes; the database's own backup for the database; both stored off the cluster.

**The object-store target.** Velero and operators such as CloudNativePG write to an S3-compatible object store. Cloud object storage (S3, Azure Blob, GCS) is the simple choice in a cloud cluster. For local and on-premises labs the usual free S3-compatible store, the MinIO community edition, is **archived and no longer distributed as binaries** (DEP-55), so do not choose it for new work. The curriculum has not yet standardised a replacement (an open project decision); candidates such as Garage, SeaweedFS or Ceph's object gateway must be checked for licence, maintenance and compatibility with the backup tool before you adopt one. This is why this lesson's lab practises the principle without an object store: a dump, a deleted namespace and a restore.

**A backup you have not restored is a hope.** Test restores on a schedule into a scratch namespace or cluster, and measure how long they take.

### 4.8 RPO and RTO for Brewbase

Two numbers drive the design (their theory belongs to C16 and C22; here is the working refresher):

- **RPO (recovery point objective)**: the most data you can afford to lose, as a time window. An RPO of 15 minutes means the newest restorable data is at most 15 minutes old.
- **RTO (recovery time objective)**: the longest the service may be down while you recover.

The backup design follows from them. Worked example for the orders database:

| Design | Worst-case data loss (RPO achieved) | Notes |
|---|---|---|
| Nightly `pg_dump` at 02:00 | Up to 24 hours | Simple; fails any RPO below a day |
| Hourly `pg_dump` | Up to 1 hour | Heavy on large databases |
| Base backup nightly + continuous WAL archiving | Seconds to a few minutes (archive interval) | Point-in-time recovery; needs object storage and operator or tooling |
| Replica only (no backup) | Not a backup | Replicates mistakes |

If the business says "we can lose at most 15 minutes of orders", only WAL archiving (or very frequent snapshots) qualifies.

RTO is the sum of the steps, and you can estimate it: detect and decide (say 10 minutes), provision storage and pods (3 minutes), download the backup, restore it, replay logs. For a 20 GiB database restored at 100 MB/s, the transfer alone takes 20 x 1024 / 100 = 204.8 seconds, about 3.4 minutes; with decompression, index builds (for logical restores, often the dominant cost) and WAL replay, plan for several times that, and **measure it** in a restore drill. An RTO of 30 minutes is credible only if the drill beats it with margin.

State the pair in the schedule, for example: "orders database: RPO 5 minutes, RTO 30 minutes; nightly base backup, WAL archived continuously, 14-day retention, monthly restore drill; object store in a different failure domain".

## 5. Architecture and working principles

Why stateful faults chain. Storage failures involve several controllers in a row, and each one only knows its own step, so a fault in an early step looks like a different symptom downstream:

1. **Admission** assigns the default StorageClass to a new claim. No default means no class, which means nothing will ever try to provision it: `Pending`.
2. The **scheduler** places the pod, considering volume topology: wrong zone gives `Pending` pods, not `Pending` claims.
3. The **provisioner and PV controller** create or bind the PV: errors show as claim events.
4. The **attach/detach controller** and CSI attacher attach to the node: errors show as `FailedAttachVolume` or `Multi-Attach` on the pod.
5. The **kubelet and node plugin** stage, format and mount: `FailedMount`.
6. The container's **user and the volume's owner** decide whether it can read and write: `permission denied` in logs, usually `CrashLoopBackOff`.
7. The **application** discovers it is out of space.

Work down this list; the first step that has an error event is the place to act. That is the storage version of the outside-in method of C15-L12.

The lab's four faults line up on it: no default class (step 1), a wrong class name (step 1 again, on another claim), a permission fault (step 6) and a full scratch volume (step 7).

## 6. Real-world engineering examples

**The empty database.** After a cluster rebuild, a team's PostgreSQL pod starts cleanly on a freshly provisioned volume. Orders vanish from the dashboard; the old PV is `Released` and unmounted. They had set Retain, which saved them: they bound a claim to the old PV and the data came back. The postmortem rule: *when a database comes up faster than expected on a new cluster, check what it mounted*.

**The finalizer that was right.** A PVC stayed `Terminating` for an hour; an engineer removed its finalizer. A pod was still using the claim, and the underlying cloud volume was left attached and billing with no owner. The correct move was to scale down the StatefulSet.

**Backups that never restored.** A team had nightly volume snapshots for two years. During an incident they found the snapshots were in the same storage account that had been deleted. Their new policy: backups to a separate account, and a monthly restore drill with a recorded duration.

**The 2 a.m. disk.** A volume filled at 95% because a retention job failed silently. The alert "predict full within 24 hours", based on volume stats and a linear prediction, replaced the old "90% full" alert, giving a day of warning instead of minutes.

## 7. Technical demonstration

Illustrative shapes; the lab seeds the real faults.

```bash
kubectl -n brewbase get pods,pvc
# pod/postgres-0  0/1  Pending     pvc/data-postgres-0  Pending
kubectl -n brewbase describe pvc data-postgres-0 | tail -5
# Warning ... no persistent volumes available for this claim and no storage class is set
kubectl get storageclass          # no class is marked (default)
kubectl get pv                    # one PV Released, class standard, 1Gi, claim brewbase/data-postgres-0 (stale)
```

Reading it: the claim names no class, there is no default, and an old PV holds the data. Recover **onto the old volume**:

```bash
PV=<the released PV>
kubectl patch pv "$PV" --type=json -p='[{"op":"remove","path":"/spec/claimRef"}]'
kubectl apply -f - <<'YAML'
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: data-postgres-0, namespace: brewbase}
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: standard
  volumeName: <the released PV>
  resources: {requests: {storage: 1Gi}}
YAML
```

The StatefulSet adopts the claim `data-postgres-0` (its name is `<template>-<pod>`), the pod starts on the old data, and `SELECT count(*) FROM orders` matches the count before the incident. Backup and restore of the principle:

```bash
kubectl -n brewbase exec postgres-0 -- pg_dump -U postgres -Fc brewbase > brewbase.dump
kubectl delete namespace brewbase
kubectl apply -f manifests/                       # recreate objects from Git (the fixed manifests)
kubectl -n brewbase wait --for=condition=Ready pod/postgres-0 --timeout=180s
kubectl -n brewbase exec -i postgres-0 -- pg_restore -U postgres -d brewbase --clean --if-exists < brewbase.dump
```

`-Fc` writes the custom format, which `pg_restore` reads and can restore selectively. The restore recreates the data in a new volume; verify with a row count and a checksum query, not by looking at the pod's status.

| Common error | Cause | Fix |
|---|---|---|
| Pod starts, `orders` has 0 rows | New volume provisioned; old PV not mounted | Bind the old PV as above |
| `pg_restore: error: could not execute query: ... already exists` | Restoring into a non-empty database | `--clean --if-exists`, or restore into an empty database |
| `Multi-Attach error` after a node restart | Stale attachment | Wait, or remove the dead pod and VolumeAttachment after confirming the node is down |
| `No space left on device` writing a report | tmpfs `emptyDir` too small | Raise `sizeLimit`, review the workload |
| `permission denied` reading a Secret file | Mode 0400 root-owned, non-root container | `fsGroup` and `defaultMode: 0440` |

## 8. Hands-on lab

**C15-LAB15: Break the cluster: the database will not come back** (local-k8s, free, 75-100 minutes). Folder: `labs/LAB15_Break_The_Cluster_The_Database_Will_Not_Come_Back/`. A **broken-start** lab: `setup.sh` loads 500 orders into PostgreSQL, simulates a maintenance that leaves the data on a Retained volume, and then deploys the stack with four faults: no default StorageClass (the database claim is `Pending`), a wrong StorageClass name on a reports claim, a Secret file the non-root `orders-api` cannot read, and a reports scratch volume too small. You restore service **without losing the 500 orders**, then back up the namespace (a `pg_dump` plus manifests), delete the `brewbase` namespace and restore it, and verify the count. `check.sh` fails after setup and passes after the fixes and the drill. The scripts were written without Docker and have not been run end to end. The lab uses no object store, so Velero itself is not exercised; it is a concept here until the course picks an S3-compatible store.

## 9. Common mistakes and troubleshooting

| Mistake | Effect | Remedy |
|---|---|---|
| Letting a Pending database claim provision a new volume | Healthy but empty database | Look for an existing PV first; bind it deliberately |
| Deleting a Pending claim "to retry" | Same, or loses a bound volume | Read events first |
| Removing finalizers to clear `Terminating` | Leaked or deleted backends | Find the user (a pod) or controller; remove the cause |
| `chmod 777` or `runAsUser: 0` for permissions | Hides the real problem, weakens security | `fsGroup`, modes, one-off `chown` |
| Counting snapshots or replicas as backups | Same failure domain | Off-cluster, restored regularly |
| Backing up a live database's files | Inconsistent copy | Database-native dump or WAL archiving |
| No restore drill | Unknown RTO | Schedule drills; record durations |
| Choosing a store without checking maintenance status | Unpatched backup path | Verify licence and releases (DEP-55) |

## 10. Best practices

- Keep PVs for data of record on Retain, and set it **before** risky maintenance.
- Alert on volume fullness and its predicted time-to-full, and on PVCs Pending for more than a few minutes.
- Name StorageClasses explicitly in production manifests and keep one deliberate default.
- Run containers as non-root with `fsGroup` set; avoid privileged shortcuts.
- Use database-native backups with off-cluster storage; use Velero (or GitOps) for objects.
- State RPO and RTO per dataset, derive the schedule from them, and prove it with restore drills.
- Practise the data-loss trap in staging so the reflex "what is on the old volume?" exists.
- Write incident notes for stateful incidents: what was mounted, what was recovered, what was lost.

## 11. Knowledge check

1. A database PVC is Pending. The event says "no persistent volumes available for this claim and no storage class is set". What two causes combine here, and what must you check *before* creating a new volume?
2. The event says `storageclass.storage.k8s.io "fast-ssd" not found`. What is wrong and why can you not simply edit the claim?
3. A pod is `ContainerCreating` with `Multi-Attach error`. What does it mean, when is waiting correct, and when must you intervene?
4. A non-root container logs `permission denied` reading `/etc/app/password` from a Secret volume. Give the diagnosis commands and the fix.
5. `No space left on device` appears in a pod whose PVC is 10 Gi and 40% used. What else could be full and how do you tell?
6. A PVC is `Terminating` for an hour. What do you check first, and when (if ever) is removing the finalizer acceptable?
7. Compare Velero file-system backup with CSI snapshots, and say why neither alone is ideal for a running PostgreSQL.
8. The business wants an RPO of 15 minutes and an RTO of 30 minutes for the orders database. Which of nightly dump, hourly dump, WAL archiving plus nightly base backup meets the RPO? Estimate the transfer part of RTO for a 40 GiB restore at 100 MB/s.
9. Why is MinIO's community edition not a good choice for a new backup target, and what do you verify for any replacement?
10. After a restore the pod is Running and Ready. Name two checks that prove the data is back.

Answers: `exercises/L15_answers.md`.

## 12. Practical assignment

**Scenario.** After maintenance, Brewbase's PostgreSQL pod is `Pending`, `orders-api` crash-loops and the reports job fails. The pre-incident order count is in your lab folder.

**Task.** Run `setup.sh` of C15-LAB15, restore every workload with **no data loss**, then back up the `brewbase` namespace (database dump plus manifests), delete the namespace and restore it, and verify the order count. Write `incident.md` (Symptom, Timeline, Causes, Fix, Prevention) naming the four faults and the data-loss trap, and `backup-plan.md` for Brewbase data with RPO, RTO, schedule, storage target and drill frequency.

**Acceptance criteria** (`check.sh`): the `postgres-0`, `orders-api` and `reports` pods are Ready; the order count equals the recorded pre-incident count after the namespace restore; a default StorageClass exists; `backup/brewbase.dump` exists and is not empty; the `brewbase` namespace was recreated (a new UID); `incident.md` has five headings and mentions each cause; `backup-plan.md` states RPO and RTO. Hints: `exercises/L15_hints.md`; solution: `exercises/L15_solution.md`.

## 13. Lesson summary

- Read events first and make the smallest change; know where the data is before you fix anything.
- Pending claims: no default class, wrong class name, delayed binding (normal), zone mismatch, missing driver, quota.
- `ContainerCreating`: Multi-Attach and attach errors (VolumeAttachment), FailedMount; never force-detach from a node that might still write.
- Permission errors: user, owner, `fsGroup`, Secret `defaultMode`; no 777.
- Full volumes: persistent (expand, alert) and ephemeral (`sizeLimit`, tmpfs, eviction).
- Finalizers protect storage; remove the cause, not the finalizer.
- Backups: objects (Git, Velero) and data (database-native or snapshots/file-system), off-cluster, restore-tested; RPO and RTO drive the schedule; MinIO community is archived (DEP-55).

## 14. Further learning

Optional.

- **Velero documentation** (Velero project): https://velero.io/docs/ - Backup, Restore, Schedule, storage locations and file-system backup.
- **A visual guide on troubleshooting Kubernetes deployments** (LearnKube): https://learnkube.com/troubleshooting-deployments - complements the storage failure tables.
- **Kubernetes Failure Stories** (community): https://k8s.af/ - search for storage and data-loss incidents.
