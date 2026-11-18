# C15-L15 The database will not come back: reference solution and marking notes

`labs/LAB15_Break_The_Cluster_The_Database_Will_Not_Come_Back/solution.sh` performs the recovery, the drill and writes reference notes. The scripts passed `bash -n` but were **not run** against Docker during authoring.

## The faults

| # | Fault | Symptom | Fix |
|---|---|---|---|
| 1 | No default StorageClass; old data on a Released PV | `postgres-0` Pending, "no storage class is set" | Restore the default, but bind the old PV: remove `claimRef`, PVC with `volumeName`; count 500 |
| 2 | `reports-archive` names `standard-ssd` (missing) | `reports` Pending, class not found | Recreate the claim with `standard` |
| 3 | `orders-api` non-root, Secret mode 0400, no fsGroup | CrashLoopBackOff, permission denied | `fsGroup: 10001`, `defaultMode: 0440` |
| 4 | `reports` tmpfs scratch `sizeLimit: 8Mi` for 20 MiB | CrashLoopBackOff, No space left on device | `sizeLimit: 64Mi` |

## Drill

`pg_dump -Fc` to `backup/brewbase.dump`, manifests saved, namespace deleted, manifests re-applied, `pg_restore --clean --if-exists`, count 500, new namespace UID.

## Marking guide

- The order count equals the pre-incident count **and** the notes explain why a new empty volume would have been wrong.
- The old PV was reused through `claimRef` removal and `volumeName`, not recreated by hand.
- Each fault has a command and an output line as evidence.
- `backup-plan.md` states RPO and RTO and the schedule follows from them (WAL archiving for a few-minute RPO), names an off-cluster target without recommending the archived MinIO community edition, and schedules restore drills.
- Mark down: removing finalizers, `chmod 777`, `runAsUser: 0`, claiming snapshots are backups.
