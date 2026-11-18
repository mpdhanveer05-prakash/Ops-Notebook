# C15-L15 Stateful failure modes: knowledge check answers

1. The claim names no class **and** the cluster has no default StorageClass, so no provisioner will ever try. Before creating a new volume, check whether an existing PV holds the data: `kubectl get pv` for `Released` or `Available` volumes with matching size and class, and their `claimRef`. If one does, bind it deliberately (clear the stale `claimRef`, create a PVC with `volumeName`) instead of provisioning an empty volume.

2. The claim names a StorageClass that does not exist in this cluster (typo, or a class from another cluster). A claim's `storageClassName` is immutable, so you delete and recreate the claim with a valid class (safe only if it holds no data), or create the missing class.

3. An RWO volume is still attached to another node (an old pod is terminating, or its node died). Waiting is correct while the old pod terminates and the volume detaches normally (up to a few minutes). Intervene only when the old node is confirmed down: remove the dead pod and the stale `VolumeAttachment`, never force-detach from a node that might still write.

4. `kubectl exec <pod> -- id`, `ls -ldn /etc/app/password` (owner and mode), and the pod's `securityContext` and the volume's `defaultMode`. The Secret file is probably mode 0400 owned by root, unreadable by the non-root uid. Fix: set `fsGroup` and a group-readable `defaultMode` (0440); do not run as root or chmod 777.

5. Ephemeral storage: a tmpfs `emptyDir` (hard size limit), the container's writable layer or logs, or the node's disk. Check `df -h` inside the container for each mount, `kubectl describe pod` for eviction or ephemeral-storage messages, and the `emptyDir` `sizeLimit`.

6. Check which pod still uses the claim (`pvc-protection` finalizer keeps it until no pod mounts it) and delete or scale down that pod; read `metadata.finalizers` and describe the object. Removing a finalizer is acceptable only when the controller that owns it is permanently gone (uninstalled driver or operator) and you have confirmed the backend storage is handled (cleaned up or deliberately orphaned).

7. File-system backup reads files through the mount and works with any volume but copies a live database inconsistently. CSI snapshots are fast and volume-consistent but only crash-consistent, need driver support, and (without data movement) live in the same storage system. A running PostgreSQL needs a database-aware backup (`pg_dump`, or base backups plus WAL archiving), stored off the cluster.

8. Only WAL archiving plus nightly base backup meets a 15-minute RPO (seconds to minutes); nightly (24 h) and hourly (1 h) dumps do not. Transfer for 40 GiB at 100 MB/s: 40 x 1024 / 100 = 409.6 s, about 6.8 minutes, before decompression, index rebuilds and WAL replay, which you measure in a drill.

9. The community edition repository is archived and no binaries are distributed (DEP-55), so it gets no fixes. For any replacement verify the licence, that it is actively maintained and released, compatibility with the backup tool (Velero or the operator), and your ability to operate and secure it; or use cloud object storage.

10. Compare the row count (and a checksum or sample query) with the pre-incident value, and run an application-level check (for example place and read an order); also check that the restored objects match the expected manifests.
