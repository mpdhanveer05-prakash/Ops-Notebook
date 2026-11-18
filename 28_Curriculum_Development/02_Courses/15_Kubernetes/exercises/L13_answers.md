# C15-L13 Volumes, PersistentVolumes and StorageClasses: knowledge check answers

1. **`emptyDir`.** It lives as long as the pod on its node: it survives container restarts but not pod deletion. A PVC survives both; `hostPath` survives both but is tied to a node and is a security risk.

2. PVC: a namespaced request for storage (size, access mode, class). PV: a piece of real storage in the cluster that a claim binds to (cluster-scoped). StorageClass: a template saying which driver creates volumes and with what parameters, reclaim policy, binding mode and expansion.

3. Nothing is broken. With `WaitForFirstConsumer` the claim waits Pending until a pod that uses it exists (`kubectl describe pvc` says it is waiting for a first consumer). Create the pod; the volume is then provisioned where the pod is scheduled.

4. The PV becomes `Released`; the data and the underlying storage are kept. Before another claim can use it, an administrator must clear the stale `spec.claimRef` (making it `Available`) or bind with a PVC that names it in `volumeName`, after deciding whether the old data should be reused or wiped.

5. RWO guarantees read-write mounting from **one node** (several pods on that node may use it); it does not guarantee a single pod and does not make the volume shareable across nodes. **ReadWriteOncePod (RWOP)** guarantees a single pod.

6. Example: with `Immediate` binding, a claim is provisioned in `zone-a` before scheduling. The pod then needs a node in `zone-b` (CPU, affinity or a GPU only there) but the disk cannot attach across zones, so the pod stays Pending with a volume node-affinity conflict. `WaitForFirstConsumer` picks the node first and creates the disk in that zone.

7. `fsGroup: 999` makes the kubelet give the volume group ownership 999 (with group write) and adds 999 to the container's groups, so a non-root process can write. `OnRootMismatch` skips the recursive ownership change when the volume root already has the right ownership/permissions; on a 2 TB volume with millions of files the default (`Always`) would walk the whole tree on every mount and delay start-up for a long time.

8. Options: delete data to free space; create a bigger volume (new PVC), copy or restore the data, and switch the application over, accepting downtime; or snapshot and restore into a class that does allow expansion (if the driver supports it). You cannot edit the claim upward on a class without `allowVolumeExpansion`. Prevent it next time: enable expansion and alert early.

9. The snapshot CRDs (`VolumeSnapshotClass`, `VolumeSnapshotContent`, `VolumeSnapshot`), the cluster-wide snapshot controller, a `VolumeSnapshotClass` for the driver, and a driver that supports snapshots. Limits: usually only crash-consistent; stored in the same storage system, so they do not survive loss of that system or accidental deletion of the volume's backend; restoring needs the same cluster/driver.

10. A freshly formatted volume may contain `lost+found`, and PostgreSQL's `initdb` refuses a non-empty data directory; a subdirectory under the mount point avoids that. The password is acceptable only in a lab because it sits in plain text in a manifest and in the pod spec; real credentials come from Secrets managed securely (C15-L06, C15-L20).
