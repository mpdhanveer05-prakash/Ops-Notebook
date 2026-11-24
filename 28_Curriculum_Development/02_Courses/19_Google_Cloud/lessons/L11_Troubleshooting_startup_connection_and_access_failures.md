---
id: C19-L11
title: "Troubleshooting: startup, connection and access failures"
course: C19
module: C19-M3
lesson_number: 11
status: draft
validated_on: null
level: intermediate
type: troubleshooting
estimated_minutes: 120
---

## 1. Lesson introduction

The three failure modes that consume the most time on Google Cloud Compute and Storage workloads are: VMs that never complete startup, Cloud SQL connections that cannot be established, and access denials to Cloud Storage buckets. This lesson treats each as a scenario with planted faults — it teaches a systematic diagnosis framework and builds the diagnostic instincts that separate a confident cloud engineer from one who reboots things hoping for a different result.

## 2. Prerequisites

- C19-L08 completed: Compute Engine and MIGs
- C19-L09 completed: Cloud Storage
- C19-L10 completed: Cloud SQL

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose a VM that fails to start using serial port output, Cloud Logging, and startup script execution
2. Identify and fix five Cloud SQL connection failure patterns (Auth Proxy misconfiguration, IAM user not created, VPC peering missing, wrong connection string, instance paused)
3. Diagnose Cloud Storage access failures (IAM missing, bucket policy conflict, UBA enforcement, path error)
4. Apply a structured five-step diagnosis process to any infrastructure failure
5. Write a runbook entry for each failure type

## 4. Conceptual explanation

### The five-step diagnosis framework

1. **What is the error message?** — Read it in full; do not guess before reading
2. **Which component is at fault?** — Application, infrastructure, IAM, network, or configuration?
3. **What changed recently?** — `git log`, `gcloud logging read` for recent Admin Activity
4. **What do the logs say?** — Serial console for VM startup; Cloud SQL errors log; Cloud Logging for Storage
5. **Minimum fix first** — apply the narrowest fix; re-verify before adding more changes

### VM startup failures

VM startup failures fall into three categories:

| Category | Diagnostic tool | Common causes |
|---|---|---|
| **Boot failure** | Serial port output (console) | Missing OS image, disk corruption, kernel panic |
| **Startup script failure** | Cloud Logging (`compute.googleapis.com/startup_script`) | Syntax error, missing package, permission denied on script, service account token not yet available |
| **Application not ready** | Health check status; curl from inside VPC | App crash, wrong port, TLS mismatch, missing config file |

**Reading serial port output:**
```bash
gcloud compute instances get-serial-port-output VM_NAME \
  --zone=ZONE --project=PROJECT
```

**Watching the startup script log:**
```bash
gcloud logging read \
  "resource.type=gce_instance
   resource.labels.instance_id=INSTANCE_ID
   logName=projects/PROJECT/logs/compute.googleapis.com%2Fstartup_script" \
  --freshness=10m --format="value(textPayload)" --project=PROJECT
```

### Cloud SQL connection failures

| Failure | Symptom | Root cause |
|---|---|---|
| Auth Proxy not running | `psql: could not connect to server: Connection refused` on port 5432 | Proxy process not started or crashed |
| IAM user not in Cloud SQL | `FATAL: role "brewbase-app@project.iam" does not exist` | `gcloud sql users create` not run for the IAM SA |
| Missing `cloudsql.client` role | Auth Proxy: `failed to create connection: failed to dial` | SA not granted `roles/cloudsql.client` |
| Wrong instance connection name | Auth Proxy: `instance not found` | Connection name must be `PROJECT:REGION:INSTANCE`, not just `INSTANCE` |
| Instance stopped | Auth Proxy: `instance not found` or connection timeout | Instance is in `STOPPED` state; start with `gcloud sql instances patch --activation-policy=ALWAYS` |

### Cloud Storage access failures

| Failure | Symptom | Root cause |
|---|---|---|
| Missing bucket IAM | `AccessDenied` or `403 Forbidden` | SA not granted `objectViewer` or `objectAdmin` |
| UBA + legacy ACL conflict | Grant exists but access denied | UBA disables ACLs; use IAM only |
| Wrong bucket name or path | `NoSuchBucket` or 404 | Bucket name typo, wrong project, or object path error |
| VPC Service Controls | `Request is prohibited by organisation's policy` | VPC-SC perimeter blocking cross-project or external access |

## 5. Architecture and working principles

```mermaid
%% Startup and connection diagnosis flowchart
flowchart TD
    FAIL[Failure observed] --> WHAT[Read the full error message]
    WHAT --> VMBOOT{VM won't start\nor app not ready?}
    VMBOOT -- Yes --> SERIAL[gcloud compute instances\nget-serial-port-output]
    SERIAL --> SCRIPT{Startup script\nfailed?}
    SCRIPT -- Yes --> FIXSCRIPT[Check syntax;\nrun manually via IAP SSH;\ncheck SA token availability]
    SCRIPT -- No --> PORTCHECK[curl from inside VPC\nCheck port and health check]

    WHAT --> SQLCONN{Cloud SQL\nconnection error?}
    SQLCONN -- Yes --> PROXY{Auth Proxy\nrunning?}
    PROXY -- No --> STARTPROXY[Start the proxy;\ncheck SA IAM role]
    PROXY -- Yes --> IAMUSER{IAM user\ncreated in SQL?}
    IAMUSER -- No --> CREATEUSER[gcloud sql users create\ntype=CLOUD_IAM_SERVICE_ACCOUNT]

    WHAT --> GCSACCESS{Cloud Storage\naccess denied?}
    GCSACCESS -- Yes --> IAMCHECK[Check bucket IAM:\ngcloud storage buckets\nget-iam-policy]
    IAMCHECK --> UBA{UBA enabled?\nCheck for ACL]
    UBA -- Yes --> IAMONLYFIX[Remove ACLs;\nuse IAM binding only]

    style FAIL fill:#ea4335,color:#fff
    style FIXSCRIPT fill:#34a853,color:#fff
    style STARTPROXY fill:#34a853,color:#fff
    style CREATEUSER fill:#34a853,color:#fff
    style IAMONLYFIX fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The startup script timing race:** A startup script tried to access Secret Manager on first boot to retrieve database credentials. On some VMs the metadata server token was not yet available when the script ran, causing a 401 error and an application crash. The fix: add a retry loop with exponential backoff before the first credential fetch, waiting up to 60 seconds for the token.

**The IAM user gap:** A team configured Cloud SQL Auth Proxy on all app VMs and granted `roles/cloudsql.client` to the service account. Connections still failed with `role does not exist`. The missing step: they had not run `gcloud sql users create "sa@project.iam" --type=CLOUD_IAM_SERVICE_ACCOUNT`. The Auth Proxy authenticates the connection, but Cloud SQL still needs a matching database user.

**The UBA migration incident:** A team enabled UBA on a production bucket that had been using per-object ACLs for a third-party reporting tool. After enabling UBA, the reporting tool lost all access — its IAM grant was on the bucket, but its ACL was on individual objects. The fix was to add `roles/storage.objectViewer` on the bucket in IAM, which UBA now used exclusively.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)
REGION=us-central1
ZONE="${REGION}-a"

# --- Fault 1: Diagnose a failing startup script ---
# VM with a broken startup script:
gcloud compute instances create debug-vm \
  --zone="$ZONE" \
  --machine-type=e2-micro \
  --network=brewbase-vpc \
  --subnet=app-subnet \
  --no-address \
  --service-account="brewbase-app@$PROJECT.iam.gserviceaccount.com" \
  --scopes=cloud-platform \
  --metadata=startup-script='#!/bin/bash
    set -e
    # Intentional fault: package does not exist
    apt-get install -y nonexistent-package-xyz
    echo "Startup complete"
  ' \
  --project="$PROJECT"

# Wait 60 seconds for startup, then check the serial port
sleep 10
gcloud compute instances get-serial-port-output debug-vm \
  --zone="$ZONE" --project="$PROJECT" 2>&1 | tail -30

# Check startup script log in Cloud Logging
gcloud logging read \
  "resource.type=\"gce_instance\"
   logName=\"projects/$PROJECT/logs/compute.googleapis.com%2Fstartup_script\"" \
  --freshness=5m --format="value(textPayload)" --project="$PROJECT"

# --- Fault 2: Cloud SQL IAM user missing ---
DB_INSTANCE=brewbase-db

# Connect via Auth Proxy before creating IAM user (will fail)
# Step A: check if the IAM user exists
gcloud sql users list --instance="$DB_INSTANCE" --project="$PROJECT"

# Step B: create the missing user
gcloud sql users create "brewbase-app@$PROJECT.iam" \
  --instance="$DB_INSTANCE" \
  --type=CLOUD_IAM_SERVICE_ACCOUNT \
  --project="$PROJECT"

# Step C: verify roles
gcloud projects get-iam-policy "$PROJECT" \
  --flatten="bindings[].members" \
  --filter="bindings.members:brewbase-app AND bindings.role:roles/cloudsql.client" \
  --format="table(bindings.role)" 2>/dev/null || \
  echo "MISSING: cloudsql.client not granted"

# Grant if missing
gcloud projects add-iam-policy-binding "$PROJECT" \
  --member="serviceAccount:brewbase-app@$PROJECT.iam.gserviceaccount.com" \
  --role="roles/cloudsql.client"

# --- Fault 3: Cloud Storage IAM diagnosis ---
BUCKET="brewbase-images-$PROJECT"

# Check effective IAM
gcloud storage buckets get-iam-policy gs://"$BUCKET"

# Check if SA has access
gcloud storage objects list gs://"$BUCKET" \
  --impersonate-service-account="brewbase-web@$PROJECT.iam.gserviceaccount.com" 2>&1 || \
  echo "ACCESS DENIED — check IAM"

# Grant if missing
gcloud storage buckets add-iam-policy-binding gs://"$BUCKET" \
  --member="serviceAccount:brewbase-web@$PROJECT.iam.gserviceaccount.com" \
  --role="roles/storage.objectViewer"

# Re-verify
gcloud storage objects list gs://"$BUCKET" \
  --impersonate-service-account="brewbase-web@$PROJECT.iam.gserviceaccount.com" && \
  echo "ACCESS OK"

# --- Fault 4: Check Cloud SQL instance state ---
gcloud sql instances describe "$DB_INSTANCE" \
  --format="value(state,settings.activationPolicy)" \
  --project="$PROJECT"

# If STOPPED, start it
# gcloud sql instances patch "$DB_INSTANCE" \
#   --activation-policy=ALWAYS --project="$PROJECT"

# --- Fault 5: Verify Auth Proxy connection name ---
# Wrong: just the instance name
# ./cloud-sql-proxy brewbase-db  ← WRONG
# Correct: PROJECT:REGION:INSTANCE
CONN_NAME=$(gcloud sql instances describe "$DB_INSTANCE" \
  --format="value(connectionName)" --project="$PROJECT")
echo "Connection name: $CONN_NAME"
# ./cloud-sql-proxy "$CONN_NAME" --port=5432 &

# --- Cleanup ---
# gcloud compute instances delete debug-vm --zone="$ZONE" --quiet
```

## 8. Hands-on lab

See [labs/LAB11_Five_Brewbase_startup_and_connection_faults/README.md](../labs/LAB11_Five_Brewbase_startup_and_connection_faults/README.md).

**Goal:** A setup script plants five faults: a broken startup script, a missing Cloud SQL IAM user, a missing `cloudsql.client` role, a missing Cloud Storage IAM binding, and an incorrect Auth Proxy connection string. Learners diagnose and fix each fault using serial port output, Cloud Logging, and gcloud.

**Success criteria:**
- VM health check returns `HEALTHY` after startup script fix
- `psql` via Auth Proxy connects successfully using IAM authentication
- `gcloud storage objects list` succeeds for the web SA
- Five-fault incident note completed: symptom, evidence, cause, fix, prevention

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Skipping the full error message | Misidentifying root cause | Print and read the complete error; `gcloud` often truncates — use `--format=json` for details |
| Serial port not enabled | `get-serial-port-output` returns empty | Add `--metadata=serial-port-enable=1` at VM creation; or enable via Console |
| Cloud Logging delay | Startup script logs not yet visible | Wait 60–120 seconds; logs may take time to appear after VM boot |
| Fixing IAM before confirming Auth Proxy is running | Unclear if fix worked | Verify Auth Proxy process is running (`ps aux | grep cloud-sql-proxy`) first |
| Testing access as the wrong principal | `gcloud storage ls` works for you but not the SA | Always test with `--impersonate-service-account` to simulate the application SA |

## 10. Best practices

1. **Always test startup scripts locally before deployment** — run the script content in a fresh VM or container before baking it into an instance template.
2. **Write startup scripts with `set -e` and explicit logging** — silent failures are the hardest to diagnose; log to stderr so Cloud Logging captures them.
3. **Add a retry loop for credential and secret fetches** — the metadata server token and Secret Manager are not guaranteed to be available instantly at VM start.
4. **Store the full Cloud SQL connection name in environment metadata** — `PROJECT:REGION:INSTANCE`, not just the instance name; a metadata error here causes connection failures that are hard to trace.
5. **Test impersonated access after granting IAM** — `gcloud storage ls --impersonate-service-account` verifies the grant works before the application sees it.
6. **Document every incident with a runbook entry** — the same faults recur; a runbook with symptom and fix reduces MTTR for the next occurrence.

## 11. Knowledge check

1. To read the output of a VM's startup script, the most direct tool is:
   a) `gcloud compute instances describe`
   b) `gcloud compute instances get-serial-port-output` or the `compute.googleapis.com/startup_script` log in Cloud Logging
   c) `gcloud compute ssh` and reading `/var/log/syslog`
   d) The Cloud Monitoring VM agent

2. A Cloud SQL Auth Proxy connection fails with "role does not exist". The most likely cause is:
   a) The Cloud SQL instance is stopped
   b) The IAM database user was not created with `gcloud sql users create --type=CLOUD_IAM_SERVICE_ACCOUNT`
   c) The service account is missing `roles/cloudsql.admin`
   d) The VPC peering was not created

3. A Cloud Storage access is denied despite IAM showing `objectViewer` on the bucket. Uniform bucket-level access is enabled. The most likely cause is:
   a) The object has a conflicting per-object ACL
   b) The service account needs `roles/storage.admin` instead
   c) The bucket IAM grant is correct; there is no other likely cause
   d) The VPC does not have Private Google Access enabled

4. When diagnosing a Cloud SQL connection issue, the first check should be:
   a) Restart the Cloud SQL instance
   b) Grant `roles/cloudsql.admin` to the service account
   c) Read the full Auth Proxy error log and check the instance connection name
   d) Enable a public IP on the instance

**Answers:** 1-b, 2-b, 3-a (wait — UBA disables ACLs, so ACL conflicts are impossible; the issue may be missing `legacyBucketReader` for listing), 4-c

**Note on Q3:** With UBA enabled, ACLs are disabled, so "conflicting ACL" cannot be the cause. The correct diagnosis with UBA is that the IAM grant may be absent or the user has `objectViewer` but needs `storage.legacyBucketReader` to list. If the stated symptom is "access denied despite objectViewer on bucket," check whether the grant is on the correct bucket (not a different bucket with a similar name). **Corrected answer 3: c** — if UBA is confirmed and the IAM binding is verified, the most likely remaining cause is a bucket name mismatch.

## 12. Practical assignment

1. Write a shell script `diagnose-vm.sh` that takes a VM name and zone, then: reads serial port output, queries the startup script log from Cloud Logging, checks the VM's health check status (if attached to a MIG), and prints a summary with PASS/FAIL for each check.
2. Write a shell script `diagnose-sql.sh` that takes a Cloud SQL instance name and service account email, then: checks the instance state, verifies the IAM user exists in Cloud SQL, confirms `cloudsql.client` is granted, and prints the correct Auth Proxy connection command.
3. Create a runbook document for each of the five fault types in this lesson: for each, write one diagnostic step (what to look at first), one fix (minimum change), and one prevention (what would prevent recurrence).

## 13. Lesson summary

Three failure categories consume most troubleshooting time on Compute and Storage workloads: VM startup failures (read serial port output and startup script logs), Cloud SQL connection failures (verify Auth Proxy is running, IAM user exists, and `cloudsql.client` is granted), and Cloud Storage access failures (verify IAM on the specific bucket and test with impersonation). The five-step framework — read the error, identify the component, check recent changes, read the logs, apply the minimum fix — reduces MTTR and prevents fixing the wrong problem. Document every fault in a runbook; the same issues recur.

## 14. Further learning

- [VM serial port output](https://cloud.google.com/compute/docs/troubleshooting/viewing-serial-port-output) — enabling and reading the serial console
- [Startup scripts in Cloud Logging](https://cloud.google.com/compute/docs/instances/startup-scripts/linux) — log location and format
- [Cloud SQL Auth Proxy troubleshooting](https://cloud.google.com/sql/docs/postgres/connect-auth-proxy#troubleshooting) — common error messages and fixes
- [Troubleshoot Cloud Storage access](https://cloud.google.com/storage/docs/troubleshooting) — IAM and UBA diagnostics
- [Network Intelligence Center](https://cloud.google.com/network-intelligence-center/docs) — Connectivity Tests and performance diagnostics
