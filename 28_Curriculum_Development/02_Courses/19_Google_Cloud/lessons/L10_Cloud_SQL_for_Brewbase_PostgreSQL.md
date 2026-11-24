---
id: C19-L10
title: "Cloud SQL for Brewbase's PostgreSQL"
course: C19
module: C19-M3
lesson_number: 10
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Cloud SQL is Google Cloud's managed relational database service supporting PostgreSQL, MySQL, and SQL Server. For Brewbase, Cloud SQL hosts the primary PostgreSQL database — the transaction and order store. Managed means Google handles backups, patch management, storage auto-scaling, and HA failover. Your responsibilities are instance sizing, connection management, encryption, and understanding what "managed" does and does not cover. This lesson configures a production-equivalent Cloud SQL instance with private IP, automated backups, read replicas, and Cloud SQL Auth Proxy.

## 2. Prerequisites

- C19-L05 completed: VPC networks and Private Google Access
- C19-L02 completed: IAM and service accounts
- Familiarity with PostgreSQL and relational databases (C07 or equivalent)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create a Cloud SQL for PostgreSQL instance with private IP, automated backups, and high availability
2. Explain the difference between Cloud SQL Auth Proxy and direct private IP connections
3. Configure a read replica and promote it in a failure scenario
4. Grant database users with Cloud IAM authentication (avoid password files)
5. Take a manual backup and restore to a point in time

## 4. Conceptual explanation

### Instance configuration choices

| Option | Recommendation | Why |
|---|---|---|
| **Connectivity** | Private IP only | No public internet exposure; avoids need for authorised networks |
| **High availability** | Regional (HA) mode | Automatic failover to standby in another zone; ~60s failover time |
| **Backups** | Automated daily + PITR | Point-in-time recovery enables restore to any second in the retention window |
| **Storage** | pd-ssd with auto-increase | SSD for OLTP; auto-increase prevents full-disk outages |
| **Machine type** | Start db-custom-2-4096 | 2 vCPU, 4 GB RAM; scale up based on observed workload |
| **Database version** | POSTGRES_15 or POSTGRES_16 | Use the most recent available GA version |

### Private IP and VPC peering

When you enable private IP on a Cloud SQL instance, Google creates a **peered VPC network** in a Google-managed project and allocates an IP from your chosen allocated IP range. Your VMs connect to the instance using this private IP without traffic leaving the VPC.

**Prerequisites for private IP:**
1. Enable the Service Networking API
2. Allocate an IP range for private services: `gcloud compute addresses create google-managed-services-brewbase-vpc --global --purpose=VPC_PEERING --prefix-length=24`
3. Create the VPC peering connection: `gcloud services vpc-peerings connect`

### Cloud SQL Auth Proxy

**Cloud SQL Auth Proxy** (Auth Proxy) manages:
- TLS encryption of the connection
- IAM-based authentication (no password file)
- Automatic certificate rotation
- Local Unix socket or TCP socket to the application

The Auth Proxy runs alongside your application as a sidecar. The application connects to `localhost:5432`; the proxy forwards the connection to Cloud SQL over an encrypted IAM-authenticated channel.

```
App → localhost:5432 → Auth Proxy → TLS/IAM → Cloud SQL private IP
```

The proxy requires `roles/cloudsql.client` on the service account running it.

### IAM database authentication

Cloud SQL supports two authentication modes:
- **Built-in users** — PostgreSQL roles with passwords stored in Cloud SQL
- **IAM authentication** — a Cloud Identity user or service account authenticates using a short-lived IAM token; no password stored

For application service accounts, prefer IAM authentication via the Auth Proxy. For human DBA access, use IAM database authentication with the `--enable-iam-login` flag on the user.

### Read replicas

A **read replica** is an asynchronous copy of the primary in a different zone or region. Use cases:
- Offload read-heavy analytics queries
- Cross-region disaster recovery replica

A replica can be **promoted** to become an independent primary in a failover scenario. Promotion is irreversible — the promoted replica is no longer a replica.

## 5. Architecture and working principles

```mermaid
%% Cloud SQL HA with read replica and Auth Proxy
graph TD
    APP[App tier VM\nbrewbase-app SA] -->|localhost:5432| PROXY[Cloud SQL Auth Proxy\nsidecar]
    PROXY -->|TLS + IAM| PRIMARY[Cloud SQL PRIMARY\nbrewbase-db\nus-central1-a]
    PRIMARY -.->|HA failover\n~60s| STANDBY[Standby\nus-central1-b]
    PRIMARY -->|async replication| REPLICA[Read Replica\nus-central1-c]
    ANALYTICS[Analytics job] -->|localhost:5432| PROXY2[Auth Proxy\nsidecar]
    PROXY2 --> REPLICA

    style PRIMARY fill:#4285f4,color:#fff
    style STANDBY fill:#fbbc04
    style REPLICA fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The authorised networks footgun:** A team configured their Cloud SQL instance with a public IP and added `0.0.0.0/0` to authorised networks "temporarily" to debug a connection issue. They forgot to remove it. Three months later, a brute-force attack on a weak `postgres` password succeeded. Private IP + Auth Proxy eliminates this attack surface entirely.

**The full disk incident:** A Cloud SQL instance filled its allocated 100 GB disk during a data import. Write operations stopped; the application threw connection errors. Cloud SQL's auto-increase feature would have expanded the disk automatically, but it had been disabled to control costs. The lesson: enable storage auto-increase; monitor `database/disk/utilization` and alert at 80%.

**The PITR recovery:** A developer ran `DELETE FROM orders` without a `WHERE` clause on the production database. Because PITR was enabled, the DBA restored the database to 30 seconds before the query ran, losing less than a minute of transactions. Without PITR, the team would have restored from the previous night's backup and lost a full day.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)
REGION=us-central1
DB_INSTANCE=brewbase-db

# --- Enable required APIs ---
gcloud services enable sqladmin.googleapis.com servicenetworking.googleapis.com \
  --project="$PROJECT"

# --- Allocate IP range for private services ---
gcloud compute addresses create google-managed-services-brewbase-vpc \
  --global \
  --purpose=VPC_PEERING \
  --addresses=10.100.0.0 \
  --prefix-length=24 \
  --network=brewbase-vpc \
  --project="$PROJECT"

# Create VPC peering for private services
gcloud services vpc-peerings connect \
  --service=servicenetworking.googleapis.com \
  --ranges=google-managed-services-brewbase-vpc \
  --network=brewbase-vpc \
  --project="$PROJECT"

# --- Create Cloud SQL instance (private IP, HA) ---
gcloud sql instances create "$DB_INSTANCE" \
  --database-version=POSTGRES_15 \
  --tier=db-custom-2-4096 \
  --region="$REGION" \
  --network=brewbase-vpc \
  --no-assign-ip \
  --availability-type=REGIONAL \
  --backup-start-time=03:00 \
  --enable-bin-log \
  --retained-backups-count=7 \
  --retained-transaction-log-days=7 \
  --storage-type=SSD \
  --storage-auto-increase \
  --project="$PROJECT"

# Wait for instance to be RUNNABLE (~10 minutes)
gcloud sql instances describe "$DB_INSTANCE" \
  --format="value(state)" --project="$PROJECT"

# --- Create the Brewbase database and IAM user ---
gcloud sql databases create brewbase \
  --instance="$DB_INSTANCE" \
  --project="$PROJECT"

# Create IAM database user for the app service account
gcloud sql users create "brewbase-app@$PROJECT.iam" \
  --instance="$DB_INSTANCE" \
  --type=CLOUD_IAM_SERVICE_ACCOUNT \
  --project="$PROJECT"

# Grant the SA cloudsql.client
gcloud projects add-iam-policy-binding "$PROJECT" \
  --member="serviceAccount:brewbase-app@$PROJECT.iam.gserviceaccount.com" \
  --role="roles/cloudsql.client"

# --- Create read replica ---
gcloud sql instances create "${DB_INSTANCE}-replica" \
  --master-instance-name="$DB_INSTANCE" \
  --region="$REGION" \
  --no-assign-ip \
  --project="$PROJECT"

# --- Manual backup and PITR ---
# Create a manual backup
gcloud sql backups create \
  --instance="$DB_INSTANCE" \
  --project="$PROJECT"

# List backups
gcloud sql backups list \
  --instance="$DB_INSTANCE" \
  --project="$PROJECT"

# PITR restore to a point in time (creates a NEW instance)
# PITR_TIME="2026-11-24T10:30:00Z"   # replace with an actual timestamp
# gcloud sql instances clone "$DB_INSTANCE" "${DB_INSTANCE}-restored" \
#   --point-in-time="$PITR_TIME" \
#   --project="$PROJECT"

# --- Connect via Cloud SQL Auth Proxy (from a VM with IAP) ---
# 1. Download the Auth Proxy on the VM:
#    curl -o cloud-sql-proxy https://storage.googleapis.com/cloud-sql-connectors/cloud-sql-proxy/v2.14.1/cloud-sql-proxy.linux.amd64
#    chmod +x cloud-sql-proxy
# 2. Run the proxy:
#    ./cloud-sql-proxy "$PROJECT:$REGION:$DB_INSTANCE" --port 5432 &
# 3. Connect:
#    psql "host=127.0.0.1 user=brewbase-app@$PROJECT.iam dbname=brewbase"

# --- Promote read replica (disaster recovery test) ---
# gcloud sql instances promote-replica "${DB_INSTANCE}-replica" --project="$PROJECT"

# --- Cleanup ---
# Cloud SQL instances must be deleted individually; deletion is billable until complete
# gcloud sql instances delete "${DB_INSTANCE}-replica" --quiet
# gcloud sql instances delete "$DB_INSTANCE" --quiet
```

## 8. Hands-on lab

See [labs/LAB10_Cloud_SQL_PostgreSQL_for_Brewbase/README.md](../labs/LAB10_Cloud_SQL_PostgreSQL_for_Brewbase/README.md).

**Goal:** Create a Cloud SQL for PostgreSQL instance with private IP and HA, create the `brewbase` database, configure IAM authentication for the app service account, connect via Auth Proxy from a VM, take a manual backup, and restore to a point in time.

**Success criteria:**
- `psql` via Auth Proxy connects to the instance using IAM authentication (no password)
- `gcloud sql instances describe` shows `availabilityType: REGIONAL` and no public IP
- Manual backup appears in `gcloud sql backups list`
- Instance deleted and confirmed in `DELETE_PENDING` state

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Public IP enabled with `0.0.0.0/0` authorised networks | Security exposure | Delete the instance; recreate with private IP only |
| Missing `roles/cloudsql.client` on the proxy SA | Auth Proxy logs: `failed to create connection: dial TCP: failed to connect` | Add the IAM binding |
| VPC peering not created before instance | Private IP allocation fails | Create the peering before the instance; cannot be added after on private-IP-only instances |
| Auth Proxy version mismatch | `connection refused` on localhost | Use the latest Auth Proxy v2 release matching the Cloud SQL API version |
| PITR not enabled | Restore options limited to daily backups | Enable `--enable-bin-log` and `--retained-transaction-log-days` at instance creation |

## 10. Best practices

1. **Private IP only** — no public IP, no authorised networks. The Auth Proxy is the standard connection path.
2. **Enable PITR from day one** — PITR can only be enabled at instance creation or during a maintenance window; enabling it retroactively requires a restart.
3. **Use IAM database authentication for all service account connections** — eliminates password files and rotation burden.
4. **Set a storage auto-increase threshold and alert at 80%** — a full disk causes write failures; auto-increase prevents this, but billing can grow unexpectedly without monitoring.
5. **Never resize an instance without a maintenance window plan** — instance type changes restart the Cloud SQL instance; schedule changes during low-traffic periods.
6. **Test PITR regularly** — restore to a test instance quarterly and verify application functionality; an untested backup is not a backup.

## 11. Knowledge check

1. Cloud SQL Auth Proxy handles:
   a) IAM authentication, TLS encryption, and certificate rotation for Cloud SQL connections
   b) Query caching and connection pooling
   c) Read/write splitting between primary and replica
   d) Database schema migrations

2. Private IP on a Cloud SQL instance requires:
   a) A public IP address as a fallback
   b) Service Networking API and a VPC peering connection with an allocated IP range
   c) A NAT gateway on the VPC
   d) Cloud SQL to be in the same zone as the application VMs

3. Point-in-time recovery (PITR) requires:
   a) Daily backups only
   b) A read replica
   c) Binary logging (transaction logs) enabled on the instance
   d) Manual backup before each restore

4. When a Cloud SQL read replica is promoted:
   a) It becomes the primary and the original primary remains running as a replica
   b) It becomes an independent primary; it is no longer a replica of the original
   c) Replication is paused but can be resumed
   d) The replica is deleted and a new primary is created

**Answers:** 1-a, 2-b, 3-c, 4-b

## 12. Practical assignment

1. Use `pgBouncer` or Cloud SQL's built-in connection pooling to manage the connection count to the Cloud SQL instance. Set the maximum pool size to 10 and verify that more than 10 concurrent application connections do not exceed this limit.
2. Configure a **database flag** on the Cloud SQL instance: set `log_min_duration_statement` to 1000 (log queries taking more than 1 second). Query the Cloud SQL logs to find any slow queries.
3. Set up a **cross-region read replica** in `us-east1` as a disaster recovery replica. Document the replication lag using `pg_stat_replication` and calculate the RPO.

## 13. Lesson summary

Cloud SQL for PostgreSQL is a managed relational database service. Use private IP with no public endpoint; the Cloud SQL Auth Proxy manages encrypted IAM-authenticated connections from application VMs. Enable regional HA for automatic zone failover (~60 seconds). Enable PITR (binary logging) to restore to any second in the retention window — configure this at instance creation. IAM database authentication eliminates password management for service account connections. Read replicas offload analytics queries and can be promoted to independent primaries in disaster recovery scenarios. Enable storage auto-increase and monitor disk utilisation to prevent write failures.

## 14. Further learning

- [Cloud SQL for PostgreSQL overview](https://cloud.google.com/sql/docs/postgres) — instance configuration and feature comparison
- [Cloud SQL Auth Proxy](https://cloud.google.com/sql/docs/postgres/connect-auth-proxy) — setup, sidecar pattern, and troubleshooting
- [Private IP configuration](https://cloud.google.com/sql/docs/postgres/private-ip) — VPC peering and IP allocation
- [Point-in-time recovery](https://cloud.google.com/sql/docs/postgres/backup-recovery/pitr) — enabling PITR and restoring
- [IAM database authentication](https://cloud.google.com/sql/docs/postgres/iam-authentication) — service account and user login flow
