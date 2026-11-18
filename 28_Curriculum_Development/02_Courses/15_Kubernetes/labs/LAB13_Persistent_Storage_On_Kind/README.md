# C15-LAB13: Persistent storage on kind

## Objective

Inspect kind's default StorageClass, compare Retain with Delete by deleting claims, recover a retained volume, install the CSI hostpath driver and snapshot controller, restore a VolumeSnapshot into a new PVC and prove the data matches, and expand a volume.

## Environment and cost

Free. Linux with Docker Engine, internet access, about 3 GB free RAM. Time: 75-90 minutes. Single-node kind cluster `c15-lab13`.

## Prerequisites

C15-L13, C15-L06, C12-L12.

## Tools and versions

kind v0.33.0 (node `kindest/node:v1.37.0`, digest pinned in `files/lib.sh`), kubectl v1.37.2, Helm v4.3.2 (installed but not used here), csi-driver-host-path v1.19.0, external-snapshotter v8.7.0, `postgres:17`, `busybox:1.37`.

> Authoring note: written without Docker; **not run end to end**. Only `bash -n` and YAML parsing were run. Unverified: the names the hostpath deploy script creates (this lab assumes `statefulset/csi-hostpathplugin` in the default namespace), and that expansion of hostpath volumes updates `status.capacity`.

## What you will build

```text
standard (Delete) PVC  -> PV deleted with the claim        local-retain (Retain) PVC -> PV Released -> re-bound
csi-hostpath-sc PVC "data" -> snapshot "data-snap" -> PVC "data-restored" (same sha256) ; "data" expanded to 2Gi
```

## Steps

1. `chmod +x *.sh && ./setup.sh`; `kubectl --context kind-c15-lab13 get storageclass` shows `standard (default)`.
2. Apply `sc-retain.yaml`. Create two PVCs (`pg-delete` on `standard`, `pg-retain` on `local-retain`) and a PostgreSQL pod for each (lesson 7.2). Observe the PVCs stay `Pending` until the pods exist. Load 1,000 rows into the retain database.
3. Record the PV names, delete the pods and the claims, and run `kubectl get pv`. Expected: the Delete-class PV is gone; the Retain PV is `Released`.
4. Recover: remove `spec.claimRef` from the retained PV, create a PVC with `volumeName` set to it, start a pod, and count the rows.
5. Install the snapshot CRDs and controller (external-snapshotter v8.7.0) and the CSI hostpath driver (clone v1.19.0 and run `deploy/kubernetes-latest/deploy.sh`); create `csi-hostpath-sc` from the repo's `examples/csi-storageclass.yaml`.
6. Apply `csi-demo.yaml` (snapshot class, claim `data`, writer pod). Take `VolumeSnapshot data-snap`, restore it into `data-restored`, mount both read-only in a pod and compare `sha256sum`.
7. Expand `data` to 2Gi and watch `status.capacity`.
8. Write `~/c15-lab13/storage-report.md` (see the lesson's assignment) and run `./check.sh`. (`./solution.sh` does steps 2-7.)

## Validation

`./check.sh` checks: `local-retain` is Retain and WaitForFirstConsumer; a Retain PV is Bound again; `csi-hostpath-sc` exists; `data-snap` is `readyToUse`; `data` shows 2Gi; the SHA-256 of `orders.txt` is identical in `data` and `data-restored`; the report exists.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| PVC `Pending` for ever on `standard` | No pod uses it (delayed binding) | Create the pod |
| Pod stuck `ContainerCreating` on a CSI claim | Driver not registered yet | `kubectl get csinodes`; wait for `csi-hostpathplugin` |
| `VolumeSnapshot` not ready | Snapshot controller or CRDs missing | `kubectl -n kube-system get pods`; re-apply the manifests |
| `initdb: directory exists but is not empty` | No `PGDATA` subdirectory | Set `PGDATA` as in the lesson |
| `deploy.sh: No such file` | Wrong checkout path | Run from inside the cloned repo |

## Cleanup

`./cleanup.sh && ./check.sh --cleaned` (deleting the cluster deletes every volume).

## Stretch goals

1. Add `allowVolumeExpansion: true` to a copy of the Retain class and try to expand a local-path claim; explain the result.
2. Replace the writer pod with a PostgreSQL pod and snapshot it; discuss why a crash-consistent snapshot recovers.
3. Use a generic ephemeral volume for a scratch directory and watch the claim appear and disappear with the pod.
