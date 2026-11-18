---
id: C15-L13
course: C15
module: C15-M4
title: Volumes, PersistentVolumes and StorageClasses
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C15-L06, C12-L12]
environment: local-k8s
cost: "Free. A single-node kind cluster; the lab installs the CSI hostpath driver and the snapshot controller."
tools: ["kind v0.33.0", "kubectl", "local-path-provisioner (kind default)", "csi-driver-host-path v1.19.0", "external-snapshotter v8.7.0", "PostgreSQL 17 image"]
diagrams: [C15-D11]
labs: [C15-LAB13]
deprecations: [DEP-47]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Volumes, PersistentVolumes and StorageClasses

## 1. Lesson introduction

A Brewbase engineer deploys PostgreSQL to Kubernetes as a Deployment, loads test orders, and later rolls a new image. The pod is replaced, and the orders are gone. In C12-L12 you met this exact failure on a single Docker host and fixed it with a named volume. Kubernetes has the same problem with higher stakes: pods are replaced constantly, they move between nodes, and the machines underneath may be in different zones.

Kubernetes answers with a storage API that separates **what an application needs** ("5 GiB that survives pod restarts") from **how the cluster provides it** (a cloud disk, an NFS export, a local directory). The pieces are Volumes, PersistentVolumeClaims, PersistentVolumes, StorageClasses and CSI drivers. They are easy to use when everything works, and confusing when a claim stays `Pending` or a pod cannot start because its volume is attached somewhere else. C15-L15 is about those failures; this lesson gives you the model that makes them readable.

You will learn which kind of volume fits which job, how a PVC becomes a real disk, what access modes and reclaim policies really mean, why `WaitForFirstConsumer` exists, and how to expand a volume and take a snapshot. In the lab you do all of this on a kind cluster, ending with data restored from a snapshot into a new claim and verified by checksum.

**The problem this lesson solves:** keeping data alive across pod replacement, and understanding the storage objects well enough to provision, expand and snapshot it deliberately.

## 2. Prerequisites

- [C15-L06](L06_Configuration_And_Secrets.md): ConfigMaps and Secrets, which you will meet again as volume types.
- [C12-L12](../../12_Docker/lessons/L12_Volumes_Bind_Mounts_And_Tmpfs_Keeping_Data_And_Configuration.md): named volumes, bind mounts, tmpfs and ownership of mounted data.
- A kind cluster and `kubectl`.

**Self-check:**

1. What happens to data written inside a container's writable layer when the container is deleted? (It is lost.)
2. A non-root process cannot write to a mounted directory owned by root with mode 755. Why? (It is neither owner nor in the group; "others" lack write.)
3. What is a StorageClass-like idea you already know from clouds? (A disk type or tier, such as SSD versus HDD.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Choose among ephemeral volumes (emptyDir, configMap, projected, generic ephemeral) and persistent volumes for a workload.
2. Provision storage dynamically with PVCs and StorageClasses and explain binding, access modes and reclaim policies.
3. Explain how CSI drivers, `volumeBindingMode: WaitForFirstConsumer` and topology interact on multi-zone clusters.
4. Expand a volume and take a VolumeSnapshot where the driver supports it.

## 4. Conceptual explanation

### 4.1 Volumes that live and die with the pod

A **volume** in a pod spec is a directory that containers mount. The simplest kinds are **ephemeral**: they exist for the life of the pod and are removed with it.

| Type | What it is | Use |
|---|---|---|
| `emptyDir` | An empty directory created when the pod starts on a node; deleted when the pod leaves the node | Scratch space, caches, sharing files between containers of one pod |
| `emptyDir` with `medium: Memory` | A tmpfs (RAM) directory; counts against the container's memory limit | Small, fast, secret-ish temporary data |
| `configMap`, `secret`, `downwardAPI` | Files generated from API objects (C15-L06) | Configuration, credentials, pod metadata |
| `projected` | Combines several of the above (plus service account tokens) into one directory | One mount that mixes config and token |
| generic ephemeral volume | A PVC created from a template that is **owned by the pod** and deleted with it | Scratch space that needs a storage class, a size or snapshots, but not a life beyond the pod |

Details that matter:

- An `emptyDir` survives container restarts (the pod is the same) but not pod deletion or rescheduling. A `sizeLimit` on it is enforced by the kubelet through **eviction**: when usage exceeds the limit the pod is evicted, not simply denied more writes.
- `medium: Memory` uses RAM that is counted in the container's memory usage: a 500 MiB file there under a 256 MiB limit gets the container OOM-killed.
- A **generic ephemeral volume** looks like this:

```yaml
volumes:
  - name: scratch
    ephemeral:
      volumeClaimTemplate:
        spec:
          accessModes: [ReadWriteOnce]
          storageClassName: standard
          resources:
            requests:
              storage: 1Gi
```

  Kubernetes creates a PVC named `<pod>-scratch` owned by the pod, so it goes away with the pod. Use it when the scratch space is large or must come from a specific storage class.

**`hostPath`** mounts a path from the node's filesystem. It is tempting for "just keep the data" and a poor idea for almost everything: data is tied to one node, a different node means different (or no) data, and a pod that can mount arbitrary host paths can read kubelet credentials or overwrite system files. The Pod Security `baseline` profile (C15-L21) forbids it. Legitimate uses are node agents such as log collectors, and tests like those in this lab, where the *driver* (not your pod) uses host directories.

### 4.2 Persistent storage: three objects

Data that must outlive pods needs a second layer of objects with their own lifecycle.

- A **PersistentVolume (PV)** is a piece of storage in the cluster: a cloud disk, an NFS export, a directory on a node. It is a *cluster-scoped* resource.
- A **PersistentVolumeClaim (PVC)** is a request for storage by a user, in a namespace: "1 GiB, ReadWriteOnce, from class X". It is the application's side.
- A **StorageClass** describes a kind of storage and how to create it: the provisioner (driver), parameters (disk type, filesystem), reclaim policy, binding mode, and whether volumes can be expanded.

A pod refers to a PVC, never directly to a PV:

```yaml
spec:
  containers:
    - name: postgres
      image: postgres:17
      volumeMounts:
        - {name: data, mountPath: /var/lib/postgresql/data}
  volumes:
    - name: data
      persistentVolumeClaim:
        claimName: pg-data
```

This indirection is the point: the application says what it needs, and operators decide how it is provided. Move the same manifest from kind to a cloud cluster and the claim is satisfied by a different driver.

**Static versus dynamic provisioning.** In static provisioning an administrator creates PVs by hand and claims bind to a matching one. In **dynamic provisioning**, which is how almost everything works today, creating a PVC that names a StorageClass makes the class's provisioner create the underlying volume and the PV automatically.

### 4.3 The PVC lifecycle

1. **Pending**: the claim exists, no PV is bound. This is normal while waiting for a first consumer (see 4.6), and a problem if it persists.
2. **Bound**: a PV satisfies the claim. The binding is one-to-one and exclusive.
3. **In use**: a pod mounts it. A claim that a pod is using is protected from deletion (a finalizer, `kubernetes.io/pvc-protection`, keeps it until no pod uses it).
4. **Released**: when the claim is deleted, the PV's fate depends on its **reclaim policy**.

A PV's `status.phase` is `Available` (not bound), `Bound`, `Released` (its claim is gone, data may still be there), or `Failed`. The PVC's phases are `Pending`, `Bound` and `Lost` (its PV disappeared).

### 4.4 Access modes and volume modes

| Access mode | Short | Meaning |
|---|---|---|
| ReadWriteOnce | RWO | Read-write by **one node** (several pods on that node may share it) |
| ReadOnlyMany | ROX | Read-only by many nodes |
| ReadWriteMany | RWX | Read-write by many nodes (needs a shared filesystem driver: NFS, CephFS, cloud file services) |
| ReadWriteOncePod | RWOP | Read-write by **one pod** only (stable since Kubernetes v1.29) |

Two traps. **RWO means one node, not one pod**: two pods on the same node can both mount an RWO volume. If you need the guarantee of a single writer pod (a database), RWOP says so. Second, access modes describe what the *volume can do*; they do not make an RWO block disk shareable. A pod on a second node that tries to mount it fails with a Multi-Attach error, which C15-L15 diagnoses.

`volumeMode: Filesystem` (the default) gives the container a mounted directory, formatted by the driver. `volumeMode: Block` gives a raw block device (databases that manage their own storage, some virtualisation). Use Filesystem unless you know you need Block.

### 4.5 StorageClass, reclaim policy and the default class

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: fast
  annotations:
    storageclass.kubernetes.io/is-default-class: "false"
provisioner: ebs.csi.aws.com        # example driver name
reclaimPolicy: Delete
volumeBindingMode: WaitForFirstConsumer
allowVolumeExpansion: true
parameters:
  type: gp3
```

- **`provisioner`** names the CSI driver that creates volumes. **`parameters`** are passed to that driver and are driver-specific.
- **`reclaimPolicy`**: **Delete** (the default for dynamically provisioned volumes): deleting the PVC deletes the PV *and the underlying storage*. **Retain**: deleting the PVC leaves the PV, in `Released` state, with the data intact; a human decides what to do next. (A `Recycle` policy existed and is removed.) For data you cannot regenerate, use Retain, or Delete combined with tested backups; for scratch and caches use Delete.
- A **default StorageClass** is the one with the annotation `storageclass.kubernetes.io/is-default-class: "true"`. A PVC that names no class gets it. If the cluster has **no** default and the PVC names none, the claim stays Pending forever, a classic failure (C15-L15). kind ships a default class named `standard`.
- The reclaim policy of an existing PV can be changed (`kubectl patch pv <name> -p '{"spec":{"persistentVolumeReclaimPolicy":"Retain"}}'`); the class's policy applies only to volumes created afterwards. Setting Retain on a PV *before* you delete a claim is a standard way to protect data during a risky operation.

### 4.6 CSI drivers and where they run

The **Container Storage Interface (CSI)** is the standard that lets storage vendors write one driver that works in every orchestrator. The in-tree drivers that used to be compiled into Kubernetes (for example the cloud-provider volume plugins) were migrated to CSI and the in-tree cloud code removed (DEP-47, removed from v1.31). A cluster that needs cloud disks therefore needs the provider's CSI driver installed (managed services do it for you).

A CSI driver has two halves:

- A **controller plugin** (a Deployment) with sidecar containers maintained by the Kubernetes project: **external-provisioner** (watches PVCs, calls `CreateVolume`, creates the PV), **external-attacher** (attaches volumes to nodes for drivers that need it), **external-resizer** (grows volumes) and **external-snapshotter** (creates snapshots).
- A **node plugin** (a DaemonSet, one pod per node) with the **node-driver-registrar** sidecar, which registers the driver with the kubelet. The kubelet calls it to stage, format and mount volumes on its node.

So "the volume will not mount" is a question about which half failed: the controller (cannot create or attach) or the node plugin (cannot mount on this node). `kubectl get csidrivers`, `kubectl get csinodes` and the pods of the driver tell you what is installed.

### 4.7 Binding mode, zones and `WaitForFirstConsumer`

In a cloud, a disk lives in one zone and can attach only to nodes in that zone. Consider the default binding mode, **`Immediate`**: the PVC is provisioned as soon as it is created, so the driver picks a zone (maybe `zone-a`) knowing nothing about pods. Later the scheduler wants to place the pod on a node in `zone-b` because of CPU, affinity or spreading. The pod cannot use a `zone-a` disk, and it stays `Pending` with a volume node-affinity conflict.

**`volumeBindingMode: WaitForFirstConsumer`** fixes this by waiting. The PVC stays `Pending` ("waiting for first consumer") until a pod that uses it is created. The scheduler then chooses a node taking the volume's constraints into account, and records the chosen node on the PVC; only then does the provisioner create the volume in that node's zone. The created PV carries `nodeAffinity` for that topology, and the pod is always scheduled where its volume is. `allowedTopologies` on a StorageClass can restrict which zones are acceptable.

The sequence is in the diagram.

```mermaid
%% C15-D11 PVC to PV to CSI driver dynamic provisioning
%% Used in: C15-L13. Alt text: Sequence of dynamic provisioning with WaitForFirstConsumer: the user creates a PVC that stays Pending, the scheduler places the pod on a node and annotates the PVC with that node, the CSI external-provisioner calls the driver to create the volume, a PV is created and bound, the attacher and node plugin make the volume available, and the kubelet mounts it into the container.
sequenceDiagram
    autonumber
    participant U as User
    participant API as API server
    participant S as Scheduler
    participant P as external-provisioner (CSI controller)
    participant D as CSI driver / storage backend
    participant K as kubelet and CSI node plugin
    U->>API: create PVC (StorageClass fast, WaitForFirstConsumer)
    Note over API: PVC stays Pending: no consumer yet
    U->>API: create Pod that uses the PVC
    S->>API: schedule Pod to node-b, record selected node on the PVC
    P->>API: sees PVC with selected node
    P->>D: CreateVolume (size, topology of node-b)
    D-->>P: volume id
    P->>API: create PV (nodeAffinity node-b, claimRef = PVC)
    API-->>U: PVC Bound
    K->>D: NodeStage and NodePublish: attach if needed, format, mount
    K->>K: bind-mount the volume into the container
    Note over U,K: On delete: PVC removed, reclaimPolicy Delete asks the driver to DeleteVolume, Retain keeps the PV as Released
```

*Figure C15-D11: dynamic provisioning with WaitForFirstConsumer, from claim to mounted volume.*

1. The user creates a PVC that names a StorageClass with `WaitForFirstConsumer`.
2. The PVC stays `Pending`: there is nobody to place yet. This is expected, not a fault.
3. The user creates a pod that uses the PVC.
4. The scheduler picks a node and writes the selected node on the PVC.
5. The external-provisioner sees the PVC with a selected node.
6. It calls the driver's `CreateVolume`, passing the node's topology.
7. The driver creates the disk in that zone and returns its identifier.
8. The provisioner creates a PV with node affinity and binds it to the PVC.
9. The PVC becomes `Bound` and the kubelet, through the CSI node plugin, attaches (if needed), formats and mounts the volume.
10. The kubelet bind-mounts it into the container. On deletion, the reclaim policy decides between deleting the disk and keeping the PV.

*Alt text: A sequence from PVC creation through scheduler node selection, provisioner and driver creating the volume, PV binding and kubelet mounting; the PVC waits Pending until a pod exists.*

A common misreading: a Pending PVC with `WaitForFirstConsumer` and **no pod yet** is working correctly. `kubectl describe pvc` shows the event "waiting for first consumer to be created before binding".

### 4.8 Ownership: fsGroup and non-root images

A mounted volume is a filesystem with its own owners. A non-root container (as C12 and the restricted Pod Security profile require) that cannot write the mount fails with `permission denied`. In pod `securityContext`:

```yaml
securityContext:
  runAsUser: 999
  runAsGroup: 999
  fsGroup: 999
  fsGroupChangePolicy: OnRootMismatch
```

`fsGroup` makes the kubelet set the group ownership of the volume (for drivers that support it) to that group and add it to the container's supplementary groups, with group-write permission. `fsGroupChangePolicy: OnRootMismatch` skips the recursive ownership change if the volume's root directory already has the right owner, which avoids very slow startups on volumes with millions of files (the default, `Always`, rewalks the whole tree on every mount). Remember that not every driver or volume type honours `fsGroup`, and some local-path style provisioners create world-writable directories that hide the problem until you move to a real driver.

### 4.9 Expansion and snapshots

**Expansion.** If the StorageClass has `allowVolumeExpansion: true` and the driver supports it, you grow a claim by editing `spec.resources.requests.storage` to a larger value (shrinking is not supported). The resizer grows the volume and the kubelet grows the filesystem, often while the pod keeps running. The claim's `status.capacity` shows the new size when done, and a condition such as `FileSystemResizePending` appears while a node step remains. Not every class allows it: check before you rely on it.

**Snapshots.** Snapshots are CRDs, not core objects: `VolumeSnapshotClass` (which driver, and `deletionPolicy`), `VolumeSnapshot` (the user's request, namespaced) and `VolumeSnapshotContent` (the real snapshot, cluster-scoped, analogous to PV). You must install the CRDs and the **snapshot controller** (cluster-wide, once) from the external-snapshotter project, and the driver must support snapshots. To **restore**, create a new PVC whose `dataSource` is the VolumeSnapshot:

```yaml
spec:
  storageClassName: csi-hostpath-sc
  dataSource:
    name: data-snap
    kind: VolumeSnapshot
    apiGroup: snapshot.storage.k8s.io
  accessModes: [ReadWriteOnce]
  resources: {requests: {storage: 1Gi}}
```

Be careful with what a snapshot is: usually **crash-consistent** (as if the power was cut), which databases recover from but which can be inconsistent for applications that hold data in memory, and stored **in the same storage system** as the volume, so it does not protect against losing that system. Snapshots are a fast restore point, not a backup (C15-L15, C24).

### 4.10 What kind provides

kind clusters include **local-path-provisioner** (the `rancher.io/local-path` provisioner): it creates a directory on the node and a PV with node affinity to it. The `standard` class uses it with `WaitForFirstConsumer` and `reclaimPolicy: Delete`. It does **not** support expansion or snapshots, and the data lives in the node container, so deleting the cluster deletes it. For practising snapshots, the lab installs **csi-driver-host-path**, a CSI reference driver that supports snapshots and expansion and exists for testing, not production.

## 5. Architecture and working principles

Put the controllers in order and you can predict every state:

- The **PV controller** in kube-controller-manager binds static PVs to PVCs.
- The **external-provisioner** (CSI) creates volumes and PVs for dynamic claims, and deletes them for `Delete`-class releases.
- The **scheduler** takes volume topology into account (the VolumeBinding plugin) and, for delayed binding, selects the node.
- The **attach/detach controller** and the external-attacher make volumes available to nodes for drivers that attach (cloud block disks); `VolumeAttachment` objects record this.
- The **kubelet** with the CSI node plugin stages and mounts the volume, applies `fsGroup`, and reports volume stats used for eviction and metrics.

Where the data really lives, by example:

| Environment | Backing storage | Moves with the pod? | Survives node loss? |
|---|---|---|---|
| kind local-path | Directory in a node container | No (pinned to a node) | No |
| Cloud block disk (EBS, Azure Disk, Persistent Disk) | Zonal network disk | Within one zone | Yes (data), after detach and reattach |
| NFS or cloud file share | Shared filesystem | Yes, any node | Yes |
| Local NVMe via a local PV | Disk on one machine | No | No, unless the app replicates |

This is why the **application's** replication strategy matters: a database on local disks needs its own replication (C15-L14), while a database on a network disk can be restarted elsewhere in the same zone.

## 6. Real-world engineering examples

**The silent Delete.** A team scales a StatefulSet to zero for a migration and deletes its PVCs to "start clean". The class has `reclaimPolicy: Delete`, and the cloud disks, with a year of data, are deleted with them. After that incident the production class is Retain, and the runbook's first step before touching claims is `kubectl get pv -o custom-columns=NAME:.metadata.name,RECLAIM:.spec.persistentVolumeReclaimPolicy,STATUS:.status.phase`.

**Pending in the wrong zone.** A three-zone cluster used `Immediate` binding. A pod with a GPU toleration could only run in `zone-c`, but its claim had been created in `zone-a`. Switching the class to `WaitForFirstConsumer` for new claims and recreating the old one in the right zone fixed it.

**A scratch cache on the wrong medium.** A thumbnail service wrote 3 GiB of temporary images to `emptyDir` on nodes with small root disks, and the kubelet evicted its pods under disk pressure. The fix was a generic ephemeral volume on a larger class plus a `sizeLimit`.

**Expansion at 2 a.m.** A queue volume reached 95%. Because the class allowed expansion, an engineer edited the PVC from 20Gi to 40Gi and the filesystem grew without a restart. Had the class lacked `allowVolumeExpansion`, the fix would have been a new volume and a data migration under pressure: a good reason to enable it up front.

## 7. Technical demonstration

Commands for Linux against the lab cluster (`c15-lab13`, one node); output shapes only.

### 7.1 Look at what exists

```bash
kubectl get storageclass
kubectl get storageclass standard -o yaml
kubectl get pv,pvc -A
```

```text
NAME                 PROVISIONER             RECLAIMPOLICY   VOLUMEBINDINGMODE      ALLOWVOLUMEEXPANSION
standard (default)   rancher.io/local-path   Delete          WaitForFirstConsumer   false
```

### 7.2 A claim that waits, then binds

```bash
cat <<'YAML' | kubectl apply -f -
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: pg-data}
spec:
  accessModes: [ReadWriteOnce]
  resources: {requests: {storage: 1Gi}}
YAML
kubectl get pvc pg-data
kubectl describe pvc pg-data | grep -A3 Events
```

```text
NAME      STATUS    VOLUME   CAPACITY   ACCESS MODES   STORAGECLASS   AGE
pg-data   Pending                                      standard       <age>
```

The event says it is waiting for a first consumer. Then a pod:

```bash
cat <<'YAML' | kubectl apply -f -
apiVersion: v1
kind: Pod
metadata: {name: pg}
spec:
  securityContext: {fsGroup: 999}
  containers:
    - name: postgres
      image: postgres:17
      env:
        - {name: POSTGRES_PASSWORD, value: labonly}
        - {name: PGDATA, value: /var/lib/postgresql/data/pgdata}
      volumeMounts: [{name: data, mountPath: /var/lib/postgresql/data}]
  volumes:
    - name: data
      persistentVolumeClaim: {claimName: pg-data}
YAML
kubectl wait --for=condition=Ready pod/pg --timeout=180s
kubectl get pvc,pv
```

`POSTGRES_PASSWORD` here is a lab-only value; real credentials come from Secrets (C15-L06). `PGDATA` points to a subdirectory because PostgreSQL refuses to initialise in a directory that contains `lost+found` or other entries, which freshly formatted volumes may have. The PVC is now `Bound` and a PV exists with a name like `pvc-<uid>`.

### 7.3 Retain versus Delete

```bash
kubectl delete pod pg
kubectl delete pvc pg-data
kubectl get pv
```

With the `standard` class (Delete) the PV is gone. With a class that has `reclaimPolicy: Retain`, `kubectl get pv` shows the PV with status `Released` and the data still on the node. To reuse it, remove the stale binding and claim it by name:

```bash
kubectl patch pv <name> --type=json -p='[{"op":"remove","path":"/spec/claimRef"}]'
```

Then a new PVC with `volumeName: <name>` and the same `storageClassName` binds to it. This is the manual recovery path for "I deleted the claim by mistake".

### 7.4 Snapshot and restore with the CSI hostpath driver

```bash
kubectl apply -f volumesnapshot-crds-and-controller   # external-snapshotter v8.7.0 (the lab script does this)
# deploy csi-driver-host-path v1.19.0 with its deploy script (the lab script does this)
kubectl apply -f - <<'YAML'
apiVersion: snapshot.storage.k8s.io/v1
kind: VolumeSnapshotClass
metadata: {name: csi-hostpath-snapclass}
driver: hostpath.csi.k8s.io
deletionPolicy: Delete
YAML
kubectl apply -f - <<'YAML'
apiVersion: snapshot.storage.k8s.io/v1
kind: VolumeSnapshot
metadata: {name: data-snap}
spec:
  volumeSnapshotClassName: csi-hostpath-snapclass
  source: {persistentVolumeClaimName: data}
YAML
kubectl get volumesnapshot data-snap -o jsonpath='{.status.readyToUse}{"\n"}'
```

`true` means the snapshot exists. Restore it into a new PVC with the `dataSource` of section 4.9, mount both claims in a pod, and compare checksums with `sha256sum`: equal sums prove the restore. Expansion is one edit:

```bash
kubectl patch pvc data -p '{"spec":{"resources":{"requests":{"storage":"2Gi"}}}}'
kubectl get pvc data -o jsonpath='{.status.capacity.storage}{"\n"}'
```

### 7.5 Common errors

| Symptom | Cause | Fix |
|---|---|---|
| PVC `Pending`, event "waiting for first consumer" | Expected with delayed binding | Create the consuming pod |
| PVC `Pending`, event "no persistent volumes available" / no storage class | No default class and none named | Name a class or mark one default |
| Pod `Pending`: "volume node affinity conflict" | Volume bound in a zone the pod cannot use | Use `WaitForFirstConsumer`; recreate the claim |
| `error: persistentvolumeclaims "x" is forbidden: only dynamically provisioned pvc can be resized` / "volume expansion not supported" | Class lacks `allowVolumeExpansion` or driver cannot | Check class and driver; plan a migration |
| `initdb: directory exists but is not empty` | Mounted root contains `lost+found` | Use a `PGDATA` subdirectory |
| `permission denied` on the mount | Ownership vs non-root user | `fsGroup` (C15-L15) |
| `VolumeSnapshot` never `readyToUse` | CRDs/controller missing or driver lacks snapshots | Install the controller; check driver logs |

## 8. Hands-on lab

**C15-LAB13: Persistent storage on kind** (local-k8s, free, 75-90 minutes). Folder: `labs/LAB13_Persistent_Storage_On_Kind/`.

You will inspect kind's default StorageClass, create PVCs for PostgreSQL, compare Retain with Delete by deleting claims, recover a retained PV, install the CSI hostpath driver and the snapshot controller, take a VolumeSnapshot of a volume holding 1,000 lines of data, restore it into a new PVC, expand a volume, and prove the restored data matches by SHA-256 checksum. `check.sh` verifies each outcome live. The scripts were written without Docker and have not been run end to end. The website's **SIM-K8S** simulations will include a PVC binding walk-through.

## 9. Common mistakes and troubleshooting

| Mistake | Effect | Remedy |
|---|---|---|
| Treating `Pending` with `WaitForFirstConsumer` as a fault | Wasted debugging | Create the pod; read the event |
| Using `hostPath` for application data | Data tied to a node, security risk | PVC with a CSI class |
| Deleting a PVC under a `Delete` class | Data destroyed | Set Retain first; have backups |
| Assuming RWO means one pod | Two pods write the same disk on one node | RWOP for single-writer guarantees |
| Relying on snapshots as backups | Same failure domain | Copy data off-system (C15-L15, C24) |
| Shrinking a claim | Not supported | Migrate to a new, smaller volume |
| No `fsGroup` with a non-root image | `permission denied` | `fsGroup` and `fsGroupChangePolicy: OnRootMismatch` |
| Forgetting that kind's data lives in the node container | `kind delete cluster` erases it | Treat kind storage as disposable |
| Mounting a volume over the image's data without a subdirectory | `initdb` refuses the directory | `PGDATA` subdirectory |

## 10. Best practices

- Name a StorageClass explicitly in production claims; keep exactly one default class and know which.
- Use `WaitForFirstConsumer` for zonal storage.
- Choose Retain (or strong backups) for data you cannot regenerate; patch existing PVs before risky changes.
- Enable `allowVolumeExpansion` when the driver supports it and monitor usage so you expand before 90%.
- Use RWOP for single-writer databases when the driver supports it.
- Set `runAsNonRoot`, `fsGroup` and `fsGroupChangePolicy: OnRootMismatch` for non-root workloads.
- Put limits (`sizeLimit`, resource requests for ephemeral storage) on `emptyDir`.
- Treat snapshots as restore points; keep tested off-cluster backups for real recovery.
- Install the CSI driver and the snapshot controller as part of cluster provisioning and pin their versions.

## 11. Knowledge check

1. Which volume type survives a container restart but not deletion of the pod: `emptyDir`, a PVC or `hostPath`?
2. Explain the difference between a PVC, a PV and a StorageClass in one sentence each.
3. A PVC has been `Pending` for 10 minutes. Its StorageClass uses `WaitForFirstConsumer` and no pod references it. Is anything broken? What do you do next?
4. Reclaim policy: you delete a PVC under a Retain class. What is the PV's status, what happens to the data, and what must you do before another claim can use the PV?
5. What does RWO guarantee, and what does it not? Which mode guarantees a single pod?
6. Explain, with an example, the failure that `WaitForFirstConsumer` prevents on a three-zone cluster.
7. (Read the YAML) A pod spec has `fsGroup: 999` and `fsGroupChangePolicy: OnRootMismatch`. What does each do and why is the second useful on a 2 TB volume?
8. A StorageClass has `allowVolumeExpansion: false`. A claim is 95% full. What are your options?
9. List the objects you need to install (beyond the driver) to take a VolumeSnapshot, and name two limits of snapshots as protection.
10. Why does the lab put PostgreSQL's data in a `PGDATA` subdirectory, and why is the lab's password acceptable only in a lab?

Answers: `exercises/L13_answers.md`.

## 12. Practical assignment

**Scenario.** Brewbase's dev database runs on kind and the team lost data twice when claims were deleted. Prove a safer setup.

**Task.** Complete C15-LAB13 and write `storage-report.md` containing: (1) the StorageClass table (name, provisioner, reclaim policy, binding mode, expansion) for the classes in your cluster and which is default; (2) the PV status table before and after deleting a Retain claim and a Delete claim; (3) the steps to recover the retained PV; (4) the snapshot and restore commands you used and the two SHA-256 values; (5) a recommendation: which class and reclaim policy Brewbase's production database should use and why.

**Acceptance criteria** (`check.sh`): the `local-retain` class (Retain, WaitForFirstConsumer) exists; a PV with Retain policy exists and has been rebound; the `csi-hostpath-sc` class exists; a VolumeSnapshot is `readyToUse`; the restored claim's `orders.txt` has the same SHA-256 as the original's; the original claim has been expanded to 2Gi; `storage-report.md` exists. Hints and solution: `exercises/L13_hints.md`, `exercises/L13_solution.md`.

## 13. Lesson summary

- Ephemeral volumes (`emptyDir`, config volumes, generic ephemeral) live with the pod; persistent data needs a PVC.
- A PVC requests, a PV provides, a StorageClass says how; dynamic provisioning creates PVs on demand.
- Access modes: RWO is one node, RWOP is one pod, RWX needs shared filesystem storage.
- `reclaimPolicy` Delete destroys the data with the claim; Retain keeps the PV as Released for manual recovery.
- CSI drivers have a controller half (provision, attach, resize, snapshot) and a node half (mount).
- `WaitForFirstConsumer` creates the volume where the pod lands; a Pending claim without a pod is normal.
- `fsGroup` and `fsGroupChangePolicy` solve non-root ownership; expansion and snapshots depend on class and driver; snapshots are not backups.

## 14. Further learning

Optional.

- **Kubernetes documentation** (Kubernetes project): https://kubernetes.io/docs/home/ - the Storage concepts: Persistent Volumes, Storage Classes, Volume Snapshots.
- **kind** (Kubernetes SIG Testing): https://kind.sigs.k8s.io/ - how the default `standard` class and local-path provisioner work in kind.
- **Velero documentation** (Velero project): https://velero.io/docs/ - how volumes are backed up beyond snapshots; used in C15-L15.
