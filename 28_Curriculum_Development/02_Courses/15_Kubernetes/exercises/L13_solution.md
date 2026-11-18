# C15-L13 Persistent storage on kind: reference solution and marking notes

`labs/LAB13_Persistent_Storage_On_Kind/solution.sh` performs the lab and writes `evidence.txt` and a reference `storage-report.md`. The scripts passed `bash -n` but were **not run** against Docker during authoring.

## Reference sequence

```bash
kubectl apply -f sc-retain.yaml
# PVCs pg-delete (standard) and pg-retain (local-retain), PostgreSQL pods with fsGroup 999 and a PGDATA subdirectory
kubectl delete pod pg-delete pg-retain; kubectl delete pvc pg-delete pg-retain
kubectl get pv                                  # Delete PV gone; Retain PV Released
kubectl patch pv <retained> --type=json -p='[{"op":"remove","path":"/spec/claimRef"}]'
# PVC pg-retain-again with volumeName: <retained>; rows still 1000
# snapshot CRDs v8.7.0 + controller, csi-driver-host-path v1.19.0 deploy script, csi-hostpath-sc
# claim data + writer pod -> VolumeSnapshot data-snap -> PVC data-restored (dataSource) -> sha256 equal
kubectl patch pvc data -p '{"spec":{"resources":{"requests":{"storage":"2Gi"}}}}'
```

## Marking guide

| Criterion | Evidence |
|---|---|
| Class table | Names, provisioners, reclaim policy, binding mode, expansion; default class identified |
| Retain vs Delete | PV list before and after; the Retain PV `Released`, the Delete PV gone |
| Recovery | claimRef removed (not the PV deleted), new claim bound via `volumeName`, row count intact |
| Snapshot and restore | `readyToUse: true`, a PVC with a `dataSource`, two equal SHA-256 values |
| Expansion | PVC request and `status.capacity` both 2Gi |
| Recommendation | Retain or backed-up Delete, WaitForFirstConsumer, expansion on, snapshots not counted as backups |

Mark down: recreating the PV by hand instead of clearing `claimRef`, `hostPath` shortcuts, claims that a snapshot "is a backup", unverified checksum claims.
