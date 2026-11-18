# C15-LAB15: Break the cluster: the database will not come back

## Objective

Restore a PostgreSQL stack after a simulated maintenance **without losing data**, fix three more storage faults, then back up the namespace, delete it, restore it and verify the order count.

## Environment and cost

Free. Linux with Docker Engine, internet access, about 3 GB free RAM. Time: 75-100 minutes. Single-node kind cluster `c15-lab15`. **Do not read `files/`, `setup.sh` or `solution.sh` before you try.**

## Prerequisites

C15-L15, C15-L14, C15-L13.

## Tools and versions

kind v0.33.0 (node `kindest/node:v1.37.0`, digest pinned in `files/lib.sh`), kubectl v1.37.2, `postgres:17`, `busybox:1.37`. No object store and no Velero: the backup uses `pg_dump` (MinIO community is archived, DEP-55; Velero is a concept in this lesson).

> Authoring note: written without Docker; **not run end to end**. Only `bash -n` and YAML parsing were run. This is a broken-start lab: `check.sh` is designed to fail right after `setup.sh` and pass after `solution.sh`.

## What you will build

```text
broken: postgres-0 Pending | orders-api CrashLoop | reports Pending -> restore -> pg_dump -> delete namespace -> restore -> 500 orders
```

## Steps

1. `chmod +x *.sh && ./setup.sh` (loads 500 orders, then breaks things). Note `~/c15-lab15/pre-incident-order-count.txt`.
2. Start with `kubectl -n brewbase get pods,pvc`, `kubectl get pv`, `kubectl get storageclass` and the events. Work out where the data is before you change anything.
3. Restore the database onto its **existing data**. Check the order count.
4. Fix `orders-api` and `reports` one at a time; read each failure from logs and events.
5. Back up: `pg_dump -Fc` into `~/c15-lab15/backup/brewbase.dump` and keep your manifests in `backup/`.
6. Delete the `brewbase` namespace, re-create it from your manifests, restore the dump, and verify the count.
7. Write `incident.md` and `backup-plan.md` (RPO, RTO, schedule, target, drills).
8. `./check.sh`.

## Validation

`./check.sh`: a default StorageClass exists; `postgres-0` Ready; `orders-api` and `reports` available; order count equals the pre-incident count; the namespace has a new UID; the dump exists; `incident.md` has five headings and names the four faults; `backup-plan.md` states RPO and RTO.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Order count is 0 | A new empty volume was provisioned | Find the Released PV; bind it with `volumeName` |
| `pg_restore: ... already exists` | Restoring into a populated database | `--clean --if-exists` |
| Namespace stuck `Terminating` | Pods or finalizers still present | Wait; inspect `kubectl get all,pvc -n brewbase` |
| Claim class cannot be edited | `storageClassName` is immutable | Delete and recreate the empty claim |

## Cleanup

`./cleanup.sh && ./check.sh --cleaned`

## Stretch goals

1. Add an alert rule (written, not applied) for "PVC Pending more than 10 minutes" and "volume predicted full in 24 hours".
2. Time the restore drill and compare it with your stated RTO.
3. Install Velero with a cloud bucket in a scratch cluster and repeat the drill with a Backup and Restore.
