---
id: C22-L17
title: "Disaster recovery testing"
course: C22
module: C22-M7
lesson_number: 17
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 160
---

## 1. Lesson introduction

A disaster recovery plan that has not been tested is a fiction. Organisations discover their DR plan does not work during a real disaster — the worst possible time to find out. This lesson teaches how to test DR procedures for Brewbase on Kubernetes using Velero for backup and restore, how to measure RTO and RPO, and how to verify that the restored state meets the SLO target.

## 2. Prerequisites

- C22-L16: Capacity planning and forecasting
- C15-L31: Kubernetes storage and persistent volumes

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Define RTO and RPO and calculate them from a DR test
2. Configure Velero to back up and restore a Brewbase namespace
3. Run a DR test exercise for Brewbase: backup, delete, restore, verify
4. Identify gaps between documented RTO/RPO targets and measured results

## 4. Conceptual explanation

### RTO and RPO

| Term | Definition | Brewbase example |
|---|---|---|
| **RPO** (Recovery Point Objective) | The maximum amount of data loss acceptable, measured in time: how far back does the restored state go? | "We can lose no more than 1 hour of orders" |
| **RTO** (Recovery Time Objective) | The maximum acceptable time to restore the service after a disaster | "The service must be restored within 2 hours" |

**How they interact:**
- Lower RPO requires more frequent backups (and more storage)
- Lower RTO requires faster restoration procedures (pre-provisioned resources, automation)
- Both have a cost: RPO = backup cost; RTO = standby infrastructure cost

**Measurement in a DR test:**
```
RPO measured = time between last backup and the simulated disaster point
RTO measured = time from disaster declaration to service restoration and SLI passing
```

### DR test types

| Type | What is tested | Risk | Frequency |
|---|---|---|---|
| **Backup verification** | Backup was created and is not corrupted | None | Daily (automated) |
| **Restore test (non-production)** | Full restore procedure to a separate environment | Low (uses separate cluster) | Monthly |
| **Failover test** | Traffic switches to the DR environment | Medium (DR environment becomes production briefly) | Quarterly |
| **Full DR drill** | Real disaster simulation: production deleted; restore from backup | High (production is offline during the drill) | Annually |

For this lesson: a restore test to the same kind cluster (non-production context — the namespace is deleted and restored).

### Velero for Kubernetes backup

Velero backs up Kubernetes resources (Deployments, Services, ConfigMaps, Secrets) and persistent volume data. For Brewbase: the PostgreSQL PersistentVolumeClaim (PVC) contains the order data.

**Key Velero concepts:**
- **Backup**: a snapshot of a namespace (resources + PVC snapshots)
- **Schedule**: automatic recurring backups (every 1 hour → RPO of ≤1 hour)
- **Restore**: re-creates resources from a backup in a target namespace
- **BackupStorageLocation**: where backups are stored (MinIO, S3, GCS, Azure Blob)

**Note on storage:** Velero requires a compatible object store. In this lab, MinIO (S3-compatible) is used, running in-cluster on kind. In production, use a managed object store (AWS S3, GCS) in a different region than the cluster.

```yaml
# velero-backup-schedule.yaml
apiVersion: velero.io/v1
kind: Schedule
metadata:
  name: brewbase-hourly
  namespace: velero
spec:
  schedule: "0 * * * *"   # every hour on the hour
  template:
    includedNamespaces:
      - brewbase-production
    ttl: 720h              # keep for 30 days
    storageLocation: default
    volumeSnapshotLocations:
      - default
```

### DR test procedure

```
Step 1: Create a known-good state
  - Place 10 orders in Brewbase (record order IDs)
  - Take a manual backup: velero backup create brewbase-dr-test

Step 2: Verify the backup
  - velero backup describe brewbase-dr-test
  - Confirm: Phase: Completed; Items: N resources, M volumes

Step 3: Simulate the disaster (START TIMER: RTO clock)
  - kubectl delete namespace brewbase-production
  - Confirm: namespace and all resources gone

Step 4: Restore from backup
  - velero restore create --from-backup brewbase-dr-test
  - Wait for restore to complete

Step 5: Verify the restored state (STOP RTO TIMER when SLI passes)
  - kubectl get pods -n brewbase-production
  - Run SLI check: order placement must succeed
  - Run data check: the 10 orders placed in Step 1 must be retrievable

Step 6: Measure
  - RTO: time from Step 3 to end of Step 5 (target: < 2 hours)
  - RPO: orders placed between backup and disaster (target: < 1 hour's worth)
```

## 5. Architecture and working principles

```mermaid
graph TD
    PROD["Production\nbrewbase-production namespace"]
    BACKUP["Velero backup\n(every 1h, stored in MinIO)"]
    MINIO["MinIO\n(S3-compatible object store)"]
    DISASTER["Disaster simulation\nkubectl delete namespace"]
    RESTORE["Velero restore\nfrom backup"]
    VERIFY["SLI verification\norder placement + data check"]
    MEASURE["Measure RTO + RPO"]

    PROD --> BACKUP --> MINIO
    PROD --> DISASTER --> RESTORE --> VERIFY --> MEASURE
    MINIO --> RESTORE

    style DISASTER fill:#c62828,color:#fff
    style VERIFY fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The DR test that wasn't:** An Indian fintech's DR plan specified RTO of 4 hours. The plan had never been tested. During a real disaster (data center network failure), the actual recovery took 14 hours. The DR plan assumed a manual step (restore from backup) would take 30 minutes; in practice, it took 6 hours because no one had run the restore procedure before and the documentation was incomplete.

**The restore test that found the broken backup:** A platform team at a GCC ran monthly restore tests for 12 months. Month 7: the restore failed. Investigation: the Velero S3 credentials had been rotated 4 months earlier, but the Velero Secret had not been updated. For 4 months, backups had been failing silently (Velero was logging errors, but no alert had been configured for failed backups). The monthly restore test was the only mechanism that caught the gap.

**The RPO that wasn't:** A team's backup schedule ran every 6 hours. The DR test showed that placing an order between backup points and then restoring lost those orders. Product had agreed to an RPO of 1 hour. Actual RPO from the test: up to 6 hours. Fix: backup schedule changed to every 1 hour; RPO target met.

## 7. Technical demonstration

```bash
# Install Velero with MinIO backend (kind cluster)

# Step 1: Deploy MinIO in the cluster
kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: minio
  namespace: velero
spec:
  replicas: 1
  selector:
    matchLabels: {app: minio}
  template:
    metadata:
      labels: {app: minio}
    spec:
      containers:
        - name: minio
          image: minio/minio:RELEASE.2024-01-01T00-00-00Z
          args: ["server", "/data", "--console-address", ":9001"]
          env:
            - name: MINIO_ROOT_USER
              value: "minio"
            - name: MINIO_ROOT_PASSWORD
              value: "minio123"
          ports:
            - containerPort: 9000
            - containerPort: 9001
EOF

# Step 2: Install Velero CLI
curl -LO https://github.com/vmware-tanzu/velero/releases/latest/download/velero-linux-amd64.tar.gz
tar -xzf velero-linux-amd64.tar.gz
mv velero-linux-amd64/velero /usr/local/bin/

# Step 3: Install Velero in the cluster
velero install \
  --provider aws \
  --plugins velero/velero-plugin-for-aws:v1.10.0 \
  --bucket brewbase-backups \
  --secret-file ./minio-credentials \
  --use-volume-snapshots=true \
  --backup-location-config \
    region=minio,s3ForcePathStyle=true,s3Url=http://minio.velero.svc:9000

# Step 4: Create a backup
velero backup create brewbase-dr-test \
  --include-namespaces brewbase-production

# Wait for completion
velero backup describe brewbase-dr-test
# Phase: Completed
# Items: 42 resources, 1 volume

# Step 5: Simulate disaster
kubectl delete namespace brewbase-production
# Wait for deletion
kubectl get ns brewbase-production
# Error: not found

# Step 6: Restore (start timer here)
START=$(date +%s)
velero restore create --from-backup brewbase-dr-test

# Wait for pods to be Ready
kubectl wait --for=condition=Ready pod \
  -l app=orders-api -n brewbase-production --timeout=300s

# Step 7: SLI check
curl -X POST http://localhost:3000/api/orders \
  -H "Content-Type: application/json" \
  -d '{"item":"espresso","quantity":1}'
# Expected: 200 or 202

END=$(date +%s)
echo "RTO: $((END - START)) seconds ($(( (END-START)/60 )) minutes)"
```

## 8. Hands-on lab

See [labs/LAB17_dr_testing/README.md](../labs/LAB17_dr_testing/README.md).

**Goal:** Configure Velero with MinIO, create a Brewbase backup, simulate a disaster (delete the namespace), restore from backup, and measure RTO and RPO. Compare measured values to target.

**Success criteria:**
- Backup created and verified as complete
- Namespace deletion confirmed (disaster simulated)
- Restore completed and all pods Running
- SLI passes after restore (order placement returns 2xx)
- RTO measured and recorded (target: < 15 minutes for the kind lab)
- RPO assessed (orders between backup and deletion identified)

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Backup storage in the same cluster as production | Disaster that destroys the cluster also destroys the backups | Backup storage must be external to the cluster (S3, GCS, Azure Blob) |
| No alert for backup failure | Backup fails silently for months; DR plan is based on non-existent backups | Add a PrometheusRule: alert when `velero_backup_last_successful_timestamp` is > 2× the backup interval |
| DR test only tests the restore, not the SLI | Restore succeeds but application does not function correctly | Always run a functional SLI check after restore |

## 10. Best practices

1. **Test DR procedures on a schedule** — monthly restore tests; quarterly failover tests; annual full DR drill.
2. **Alert on backup failure immediately** — a failed backup that is not detected means the DR plan fails at the worst moment.
3. **Store backups in a different region** — backup storage must survive the same failure that destroyed the production cluster.
4. **Measure RTO and RPO from actual tests** — documented targets mean nothing without empirical measurements.
5. **Include application-level verification** — a restore that returns all pods to Running but leaves the application broken fails the RTO.

## 11. Knowledge check

1. RPO (Recovery Point Objective) measures:
   a) How long it takes to restore the service after a disaster
   b) The maximum acceptable data loss, measured in time — if backups run hourly, the RPO is at most 1 hour
   c) The percentage of data that must be restored
   d) The number of recovery attempts allowed per year

2. A team's DR plan specifies RTO = 2 hours. During a DR test, the restore takes 3.5 hours. The correct response is:
   a) Update the DR document to change RTO to 4 hours
   b) Identify the bottleneck in the restore procedure (slow restore, missing automation, documentation gaps) and fix it until the measured RTO meets the target
   c) Accept the gap; RTO targets are aspirational
   d) Increase the backup frequency to compensate

3. Why should backup storage be in a different region (or account) from the production cluster?
   a) Cloud providers charge less for cross-region storage
   b) If the disaster that destroyed the production cluster also affects the same region (AZ outage, zone deletion, ransomware), backups in the same region may be lost too
   c) Cross-region restore is faster than same-region restore
   d) Kubernetes does not support same-region backup storage

4. The most dangerous failure mode in a DR programme is:
   a) Backups taking too long to create
   b) Silently failing backups that are never detected — until the restore is attempted during a real disaster and fails
   c) RPO targets that are too aggressive
   d) RTO targets that require too much standby infrastructure

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Design a DR test plan for Brewbase with three test types: (a) monthly automated backup verification (what does the script check?), (b) quarterly restore test (what are the steps, what verifies success?), (c) annual full DR drill (what constitutes "disaster simulated"?). For each, define the success criteria, the owner, and the evidence required.
2. Add a PrometheusRule that alerts when `velero_backup_last_successful_timestamp{schedule="brewbase-hourly"}` is older than 90 minutes (1.5× the 1-hour backup interval). The alert should be classified as a warning (page next business day if unresolved for 2 hours). Write the alert YAML.
3. Research the difference between warm standby, cold standby, and active-active DR architectures. For Brewbase (a coffee shop ordering system serving 1000 customers per day), which architecture is appropriate given the RPO of 1 hour and RTO of 2 hours? Justify your answer with cost and complexity trade-offs.

## 13. Lesson summary

DR testing converts a DR plan from a document into a verified capability. RTO (time to restore service) and RPO (maximum data loss) must be measured from actual tests, not estimated from plans. Velero provides namespace-level backup and restore for Kubernetes, with S3-compatible object storage for durability. The backup storage must be external and in a different region. DR tests must include application-level verification (SLI passing), not just pod Running state. Alert on backup failure immediately — silent backup failures are the most dangerous failure mode in a DR programme.

## 14. Further learning

- [Velero documentation](https://velero.io/docs/) — official reference
- [Google SRE book Ch. 26: Data Integrity](https://sre.google/sre-book/data-integrity/) — data recovery and integrity
- [RTO and RPO in practice](https://sre.google/workbook/disaster-recovery-testing/) — SRE workbook section
