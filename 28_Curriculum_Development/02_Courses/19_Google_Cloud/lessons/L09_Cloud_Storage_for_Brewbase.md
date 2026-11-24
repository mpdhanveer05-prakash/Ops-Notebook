---
id: C19-L09
title: "Cloud Storage for Brewbase"
course: C19
module: C19-M3
lesson_number: 9
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Cloud Storage is Google Cloud's object storage service: immutable objects in buckets, globally accessible, with eleven-nines durability. It underpins almost everything in Google Cloud — VM disk snapshots, Cloud Build artifacts, BigQuery exports, Dataflow staging, and Cloud Functions source packages all land in Cloud Storage. This lesson covers the storage classes, access control model, lifecycle management, and signed URLs for Brewbase's image, backup, and artifact storage needs.

## 2. Prerequisites

- C19-L02 completed: IAM and service accounts
- C19-L03 completed: audit logs (Data Access logs for Cloud Storage)
- Familiarity with object storage concepts (C16-L10)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Choose the right storage class (Standard, Nearline, Coldline, Archive) for a given access pattern
2. Create buckets with uniform bucket-level access, versioning, and correct location
3. Write IAM policies on individual buckets using predefined Storage roles
4. Configure lifecycle rules to delete or transition objects by age or version count
5. Generate signed URLs for time-limited unauthenticated access to private objects

## 4. Conceptual explanation

### Storage classes

Cloud Storage charges per GB stored (per month) and per operation (Class A for writes, Class B for reads). Storage class affects the per-GB-stored price and adds a minimum storage duration charge:

| Class | Access pattern | Min storage | Per-GB cost |
|---|---|---|---|
| **Standard** | Frequently accessed | None | Highest |
| **Nearline** | Access ≤ once/month | 30 days | Lower |
| **Coldline** | Access ≤ once/quarter | 90 days | Lower still |
| **Archive** | Long-term backup; rare access | 365 days | Lowest |

Always verify current pricing — Cloud Storage rates change. Rule of thumb: Standard for active data, Nearline for monthly reports, Coldline for quarterly backups, Archive for disaster recovery images.

**Autoclass** automatically transitions objects to the optimal class based on access patterns, eliminating the need to predict access frequency.

### Uniform bucket-level access (UBA)

Google Cloud Storage has two access control models:

- **Legacy ACL** — per-object permissions using XML ACLs. Avoid in new projects.
- **Uniform bucket-level access (UBA)** — IAM-only; ACLs are disabled. Simpler, auditable, works with VPC Service Controls.

Always enable UBA (`--uniform-bucket-level-access`). Organisation policy `constraints/storage.uniformBucketLevelAccess` enforces this.

### IAM on buckets

Cloud Storage IAM roles attach to the bucket itself:

| Role | Purpose |
|---|---|
| `roles/storage.objectViewer` | Read objects in a bucket |
| `roles/storage.objectCreator` | Write (upload) objects; cannot delete or list |
| `roles/storage.objectAdmin` | Full object CRUD |
| `roles/storage.admin` | Full bucket and object administration |
| `roles/storage.legacyBucketReader` | List objects (required alongside objectViewer for `gsutil ls`) |

For Brewbase: web tier has `objectViewer` on `brewbase-images`; CI/CD pipeline has `objectCreator` on `brewbase-artifacts`.

### Versioning and lifecycle rules

**Versioning** keeps previous versions of overwritten or deleted objects. Useful for accidental deletion recovery. Charges accumulate for old versions.

**Lifecycle rules** automate transitions and deletions:

```json
{
  "rule": [
    {"action": {"type": "Delete"}, "condition": {"age": 365, "isLive": false}},
    {"action": {"type": "SetStorageClass", "storageClass": "NEARLINE"}, "condition": {"age": 30}},
    {"action": {"type": "Delete"}, "condition": {"numNewerVersions": 3}}
  ]
}
```

### Signed URLs

A **signed URL** grants time-limited access to a private object without requiring the downloader to have a Google account. Useful for sharing a generated report with an external partner or generating a pre-signed upload URL for client-side uploads.

```bash
gcloud storage sign-url gs://brewbase-reports/Q3-2026-summary.pdf \
  --duration=1h \
  --impersonate-service-account="brewbase-reports-sa@PROJECT.iam.gserviceaccount.com"
```

The signing service account needs `roles/iam.serviceAccountTokenCreator`.

## 5. Architecture and working principles

```mermaid
%% Cloud Storage buckets for Brewbase
graph LR
    WEB[Web tier VMs\nbrewbase-web SA] -->|objectViewer| IMAGES[gs://brewbase-images\nStandard class\nUBA enabled]
    CICD[Cloud Build\npipeline SA] -->|objectCreator| ARTIFACTS[gs://brewbase-artifacts\nStandard class]
    APP[App tier VMs\nbrewbase-app SA] -->|objectAdmin| REPORTS[gs://brewbase-reports\nNearline after 30d\nVersioning enabled]
    BACKUP[Backup job SA] -->|objectCreator| BACKUPS[gs://brewbase-backups\nColdline class\nArchive lifecycle 365d]

    style IMAGES fill:#4285f4,color:#fff
    style ARTIFACTS fill:#34a853,color:#fff
    style REPORTS fill:#fbbc04
    style BACKUPS fill:#ea4335,color:#fff
```

## 6. Real-world engineering examples

**The accidental `gsutil rm -r`:** A developer ran `gsutil rm -r gs://brewbase-prod-data/*` intending to clear a dev bucket. They were pointing at the wrong bucket. Without versioning enabled, all 50,000 objects were immediately unrecoverable. With versioning, the same command creates delete markers — `gcloud storage restore` recovers everything.

**The cold data storage win:** A fintech company was storing 2 TB of compliance logs in Standard class. After auditing access patterns, they found logs older than 90 days were never accessed except during annual audits. Moving to Coldline class reduced storage costs by 70% for that data tier. A lifecycle rule automates the transition going forward.

**The signed URL leak:** A developer generated a signed URL for a customer invoice and embedded it in a marketing email. The email was forwarded publicly. The URL was valid for 7 days — the entire period was a data exposure window. Lesson: set the shortest viable duration for signed URLs, and prefer one-time-use patterns where the application generates a fresh URL per authenticated request.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)

# --- Create buckets ---
# Images bucket (frequently accessed)
gcloud storage buckets create gs://brewbase-images-$PROJECT \
  --location=us-central1 \
  --default-storage-class=STANDARD \
  --uniform-bucket-level-access \
  --labels="project=brewbase,env=lab,owner=c19-l09" \
  --project="$PROJECT"

# Reports bucket with versioning and lifecycle
gcloud storage buckets create gs://brewbase-reports-$PROJECT \
  --location=us-central1 \
  --default-storage-class=STANDARD \
  --uniform-bucket-level-access \
  --labels="project=brewbase,env=lab" \
  --project="$PROJECT"

# Enable versioning
gcloud storage buckets update gs://brewbase-reports-$PROJECT \
  --versioning \
  --project="$PROJECT"

# Apply lifecycle rules
cat > /tmp/lifecycle.json <<'EOF'
{
  "rule": [
    {
      "action": {"type": "SetStorageClass", "storageClass": "NEARLINE"},
      "condition": {"age": 30, "isLive": true}
    },
    {
      "action": {"type": "Delete"},
      "condition": {"age": 365, "isLive": false}
    },
    {
      "action": {"type": "Delete"},
      "condition": {"numNewerVersions": 5, "isLive": false}
    }
  ]
}
EOF

gcloud storage buckets update gs://brewbase-reports-$PROJECT \
  --lifecycle-file=/tmp/lifecycle.json \
  --project="$PROJECT"

# --- Grant IAM on the bucket ---
# Web SA can read objects
gcloud storage buckets add-iam-policy-binding gs://brewbase-images-$PROJECT \
  --member="serviceAccount:brewbase-web@$PROJECT.iam.gserviceaccount.com" \
  --role="roles/storage.objectViewer"

# --- Upload a test object ---
echo "Brewbase Q3 report" > /tmp/q3-report.txt
gcloud storage cp /tmp/q3-report.txt gs://brewbase-reports-$PROJECT/reports/q3-2026.txt

# --- Verify versioning: overwrite and list versions ---
echo "Updated Q3 report" > /tmp/q3-report-v2.txt
gcloud storage cp /tmp/q3-report-v2.txt gs://brewbase-reports-$PROJECT/reports/q3-2026.txt

gcloud storage ls -a gs://brewbase-reports-$PROJECT/reports/q3-2026.txt
# Shows two versions: current and noncurrent

# --- Delete and restore using versioning ---
gcloud storage rm gs://brewbase-reports-$PROJECT/reports/q3-2026.txt
# Object is deleted (delete marker created)
gcloud storage ls -a gs://brewbase-reports-$PROJECT/reports/
# Delete marker visible with -a flag

# Restore: copy the noncurrent version back
# Use the generation number from gcloud storage ls -a output
# gcloud storage cp gs://brewbase-reports-$PROJECT/reports/q3-2026.txt#GENERATION \
#   gs://brewbase-reports-$PROJECT/reports/q3-2026.txt

# --- Generate a signed URL ---
# Requires a service account with iam.serviceAccountTokenCreator on itself
gcloud storage sign-url gs://brewbase-reports-$PROJECT/reports/q3-2026.txt \
  --duration=1h \
  --project="$PROJECT"

# --- Verify IAM on bucket ---
gcloud storage buckets get-iam-policy gs://brewbase-images-$PROJECT

# --- Cleanup ---
# gcloud storage rm -r gs://brewbase-images-$PROJECT
# gcloud storage rm -r gs://brewbase-reports-$PROJECT
```

## 8. Hands-on lab

See [labs/LAB09_Cloud_Storage_buckets_for_Brewbase/README.md](../labs/LAB09_Cloud_Storage_buckets_for_Brewbase/README.md).

**Goal:** Create `brewbase-images` and `brewbase-reports` buckets; enable versioning and lifecycle rules on reports; grant the web SA object viewer access; test object upload, deletion, and version restore; generate a signed URL and verify it works without authentication.

**Success criteria:**
- `gcloud storage ls -a` shows noncurrent versions after overwrite
- After `gcloud storage rm`, the previous version can be restored by copying from its generation number
- Signed URL curl returns HTTP 200 with the object content
- IAM policy on `brewbase-images` shows only the web SA as objectViewer

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| UBA not enabled | ACL-based access leaks data unexpectedly | Enable UBA; remove legacy ACLs |
| Wrong storage class for access pattern | Unexpected retrieval fees or high storage costs | Audit actual access patterns; use Autoclass if unsure |
| Bucket name reuse after delete | Bucket creation fails | Bucket names are globally unique; deleted names may be held briefly or taken by others |
| Signed URL with no service account | Error: cannot sign URL with user credentials | Use `--impersonate-service-account` with a SA that has `iam.serviceAccountTokenCreator` on itself |
| Lifecycle rules not applied | Old versions accumulate | Check rule syntax; `gcloud storage buckets describe` shows active lifecycle config |

## 10. Best practices

1. **Enable uniform bucket-level access on all new buckets** — per-object ACLs are a source of unintended public access.
2. **Enable versioning on all data buckets** — the storage overhead is small; recovery from accidental deletion is invaluable.
3. **Apply lifecycle rules to control cost** — without rules, noncurrent versions accumulate indefinitely.
4. **Assign the minimum Storage IAM role** — `objectCreator` for write-only workloads, `objectViewer` for read-only; never `storage.admin` on application service accounts.
5. **Bucket names must be treated as public** — bucket names are globally unique and visible in signed URLs; do not embed sensitive information in names.
6. **Enable Data Access audit logs for regulated buckets** — covered in C19-L03; required for compliance evidence.

## 11. Knowledge check

1. Uniform bucket-level access:
   a) Requires individual objects to have IAM policies set
   b) Disables per-object ACLs and enforces bucket-level IAM-only access control
   c) Prevents the bucket from being accessed from outside the VPC
   d) Is the default on all new buckets

2. Cloud Storage Nearline has a minimum storage duration of:
   a) 7 days
   b) 30 days
   c) 90 days
   d) 365 days

3. When you delete an object in a bucket with versioning enabled:
   a) The object is immediately permanently deleted
   b) A delete marker is created; the object data can be restored
   c) The object is moved to Archive class
   d) All previous versions are also deleted

4. A signed URL grants:
   a) Permanent access to a private object
   b) Time-limited access to a specific private object without requiring a Google account
   c) Access to all objects in a bucket
   d) Write access to a bucket

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Enable **Autoclass** on the `brewbase-images` bucket and upload objects with different access frequencies. After 24 hours, check if any objects have been downgraded to a cheaper class.
2. Configure a **notification** on the `brewbase-reports` bucket to publish a message to a Pub/Sub topic whenever an object with the prefix `reports/` is created. Verify the notification fires.
3. Set up a **cross-region replication** (bucket-level dual-region or multi-region location) for `brewbase-backups` and document the RPO (Recovery Point Objective) implications.

## 13. Lesson summary

Cloud Storage offers four storage classes — Standard, Nearline, Coldline, and Archive — with trade-offs between per-GB cost and minimum storage duration. Always enable uniform bucket-level access and use IAM roles (not legacy ACLs) for access control. Versioning protects against accidental deletion; lifecycle rules automate cost management by transitioning or deleting objects by age or version count. Signed URLs grant time-limited unauthenticated access to private objects, with duration kept as short as the use case allows. Autoclass removes the need to predict access frequency.

## 14. Further learning

- [Cloud Storage classes](https://cloud.google.com/storage/docs/storage-classes) — full class comparison and pricing links
- [Uniform bucket-level access](https://cloud.google.com/storage/docs/uniform-bucket-level-access) — migration from legacy ACLs
- [Object lifecycle management](https://cloud.google.com/storage/docs/lifecycle) — rule conditions and actions
- [Signed URLs](https://cloud.google.com/storage/docs/access-control/signed-urls) — V4 signing and best practices
- [Autoclass](https://cloud.google.com/storage/docs/autoclass) — automatic class management
