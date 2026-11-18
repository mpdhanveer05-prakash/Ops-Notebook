#!/usr/bin/env bash
# C15-LAB15 reference solution: restore onto the old volume, fix the other faults, then back up, delete the namespace and restore.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab15
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab15}"
k() { kubectl --context "$CTX" "$@"; }
kb() { kubectl --context "$CTX" -n brewbase "$@"; }
count() { kb exec postgres-0 -- psql -U postgres -d brewbase -tAc 'SELECT count(*) FROM orders' | tr -d '[:space:]'; }
mkdir -p "$LAB_DIR/backup" "$LAB_DIR/manifests"
PRE="$(cat "$LAB_DIR/pre-incident-order-count.txt")"

echo "== fault 1: no default StorageClass. Mark standard as default again"
k annotate storageclass standard storageclass.kubernetes.io/is-default-class=true --overwrite
echo "== data trap: bind the existing PV instead of letting a new empty volume be created"
PV="$(k get pv -o jsonpath='{range .items[?(@.status.phase=="Released")]}{.metadata.name}{"\n"}{end}' | head -n1)"
echo "released PV holding the data: $PV"
kb delete statefulset postgres --wait=true
kb delete pvc data-postgres-0 --ignore-not-found --wait=true
k patch pv "$PV" --type=json -p='[{"op":"remove","path":"/spec/claimRef"}]'
kb apply -f - <<YAML
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: data-postgres-0, namespace: brewbase}
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: standard
  volumeName: $PV
  resources: {requests: {storage: 1Gi}}
YAML
echo "== faults 2, 3 and 4: wrong class name, Secret mode and fsGroup, tmpfs size (apply the corrected manifests)"
kb delete deployment orders-api reports --ignore-not-found --wait=true
kb delete pvc reports-archive --ignore-not-found --wait=true
cp "$HERE/files/fixed.yaml" "$LAB_DIR/manifests/brewbase.yaml"
k apply -f "$LAB_DIR/manifests/brewbase.yaml"
kb rollout status statefulset/postgres --timeout=300s
kb rollout status deployment/orders-api --timeout=180s
kb rollout status deployment/reports --timeout=180s
echo "orders after recovery: $(count) (expected $PRE)"

echo "== back up: pg_dump (data) and manifests (objects)"
kb exec postgres-0 -- pg_dump -U postgres -Fc brewbase >"$LAB_DIR/backup/brewbase.dump"
cp "$LAB_DIR/manifests/brewbase.yaml" "$LAB_DIR/backup/manifests.yaml"
ls -l "$LAB_DIR/backup"

echo "== disaster: delete the namespace, then restore"
k delete namespace brewbase --wait=true
k apply -f "$LAB_DIR/backup/manifests.yaml"
kb rollout status statefulset/postgres --timeout=300s
kb exec -i postgres-0 -- pg_restore -U postgres -d brewbase --clean --if-exists <"$LAB_DIR/backup/brewbase.dump"
kb rollout status deployment/orders-api --timeout=180s
kb rollout status deployment/reports --timeout=180s
echo "orders after restore: $(count) (expected $PRE)"

cat >"$LAB_DIR/incident.md" <<'EOF'
# Incident: the database did not come back after maintenance

## Symptom
postgres-0 Pending, orders-api CrashLoopBackOff, reports Pending then CrashLoopBackOff.

## Timeline
1. kubectl describe pvc showed no storage class set and no default; kubectl get pv showed a Released PV with the old data (Retain).
2. Marked standard as default but did NOT let it provision a new volume; cleared the stale claimRef and bound a new claim with volumeName to the old PV; the order count matched.
3. reports claim named a missing class; orders-api logged permission denied; reports failed writing scratch.
4. Fixed each, backed up with pg_dump, deleted the namespace, restored from manifests and the dump, verified the count.

## Causes
- No default StorageClass: the postgres claim named no class (kubectl describe pvc: no storage class is set); the old data was on a Released PV.
- Wrong class name standard-ssd on the reports claim (storageclass not found); claim class is immutable so the claim was recreated.
- orders-api non-root with a Secret file mode 0400 and no fsGroup: permission denied; fixed with fsGroup and defaultMode 0440.
- reports scratch emptyDir medium Memory sizeLimit 8Mi: No space left on device writing 20 MiB; raised to 64Mi.

## Fix
Default class restored; old PV bound by volumeName; reports claim recreated with class standard; fsGroup 10001 and defaultMode 0440; sizeLimit 64Mi. Backup and restore drill completed and verified by row count.

## Prevention
Retain on data PVs before maintenance, explicit storageClassName in manifests, alerts on Pending claims and volume usage, restore drills with measured duration, tests that count rows after any restore.
EOF
cat >"$LAB_DIR/backup-plan.md" <<'EOF'
# Brewbase backup plan

Orders database: RPO 5 minutes, RTO 30 minutes.
Schedule: nightly base backup plus continuous WAL archiving to an off-cluster S3-compatible object store (cloud object storage, or a maintained local store chosen after checking licence and maintenance; MinIO community is archived), retention 14 days.
Objects: manifests in Git; Secrets from the secret manager; optional Velero schedule every 6 hours for namespace objects.
Drills: monthly restore into a scratch namespace, recording duration against the RTO and row counts against the source.
EOF
echo "Solution applied. Run ./check.sh"
