---
id: C17-L18
title: "RDS and Aurora for Brewbase's PostgreSQL"
course: C17
module: C17-M4
lesson_number: 18
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Amazon RDS (Relational Database Service) manages the operational work of running a relational database: provisioning, patching, backups, monitoring, failover, and read scaling. For Brewbase, RDS runs PostgreSQL 15 in Multi-AZ configuration, with a read replica for analytics queries from the inventory-api and Python worker.

This lesson covers RDS instance sizing, Multi-AZ vs read replicas, automated backups and manual snapshots, parameter groups, and security (encryption, IAM authentication).

## 2. Prerequisites

- Completed C17-L06 (VPC with data subnets in two AZs for the DB subnet group)
- Completed C17-L08 (security groups — `SG_DB` allows port 5432 from `SG_APP`)

## 3. Learning objectives

- Create a DB subnet group and an RDS PostgreSQL instance with Multi-AZ enabled
- Explain the difference between Multi-AZ (HA) and read replicas (read scaling)
- Create a custom parameter group and tune `max_connections` and `shared_buffers`
- Enable IAM database authentication and connect without a password

## 4. Conceptual explanation

### RDS instance classes

RDS instance classes mirror EC2 naming: `db.t3.micro` (burstable, dev/test), `db.m6g.large` (general purpose, arm64), `db.r6g.large` (memory optimized). For Brewbase: `db.t3.micro` (dev/test), `db.r6g.xlarge` (production).

**Storage types**:
- `gp3`: 20 GB–64 TB, 3000 IOPS baseline, independent throughput; **default for new instances**
- `io1`/`io2`: provisioned IOPS, up to 256,000 IOPS; for high-performance databases
- `aurora`: Aurora-specific distributed storage

**Storage autoscaling**: RDS can automatically scale storage when usage exceeds 90% of the current allocation, up to a configured maximum. Enable for production instances to prevent disk-full outages.

### Multi-AZ vs read replicas

| Feature | Multi-AZ | Read Replica |
|---|---|---|
| Purpose | High availability (HA) | Read scaling |
| Replication | Synchronous (no data loss) | Asynchronous (small lag) |
| Readable | No (standby is not readable) | Yes |
| Failover time | ~60 seconds (automatic) | Manual (must be promoted) |
| Same region | Yes (different AZ) | Yes or cross-region |
| Cost | +100% (doubles the instance) | +full instance cost per replica |

**When to use each**:
- Multi-AZ: always, for production. Automatic failover on instance failure, AZ failure, or OS patching.
- Read replica: when read traffic is high enough to cause resource contention on the primary (e.g., analytics queries from the Brewbase Python worker). One to five read replicas per primary.

### Automated backups and snapshots

**Automated backups**: RDS takes daily snapshots of the DB and transaction logs. This enables Point-in-Time Recovery (PITR) to any second within the backup retention window (1–35 days). Automated backups are stored in S3 (managed by RDS) and deleted when the retention period expires or the instance is deleted (unless `--no-delete-automated-backups` is set).

**Manual snapshots**: user-initiated, never expire automatically, survive instance deletion. Used before major version upgrades or risky schema changes.

**RTO and RPO**: with Multi-AZ + automated backups: RTO ≈ 60 seconds (failover time), RPO ≈ 0 seconds (synchronous replication, no data loss).

### Parameter groups

A parameter group is a named set of database configuration parameters applied to one or more RDS instances. Parameters are:
- **Static**: require a reboot to take effect (e.g., `max_connections`)
- **Dynamic**: apply immediately without reboot (e.g., `log_min_duration_statement`)

**Brewbase parameter group** (`brewbase-pg15`):
- `max_connections = 200` (default: `{DBInstanceClassMemory/12582912}`, often 86 for t3.micro)
- `shared_buffers = {DBInstanceClassMemory/32768}` (25% of RAM — PostgreSQL tuning)
- `log_min_duration_statement = 1000` (log queries taking > 1 second)
- `rds.force_ssl = 1` (require TLS for all connections)

### IAM database authentication

RDS supports IAM authentication for MySQL and PostgreSQL. Instead of a database password, the application generates a temporary token (valid 15 minutes) using its IAM role. The token is passed as the password in the connection string.

Benefits: no password in secrets manager (token is generated on-demand), rotating credentials is automatic (tokens expire), CloudTrail logs every IAM token generation request.

**Brewbase**: the orders-api IAM role has `rds-db:connect` permission on the `brewbase` database user.

### Key terms

| Term | Definition |
|---|---|
| DB subnet group | A set of subnets in different AZs where RDS can place instances |
| Multi-AZ | A synchronously replicated standby in a different AZ; automatic failover in ~60 seconds |
| Read replica | An asynchronously replicated, readable copy of the primary instance |
| Parameter group | A named set of database engine configuration parameters |
| PITR | Point-in-Time Recovery — restoring the database to any second within the backup window |
| IAM DB auth | Using IAM-generated tokens instead of a database password for RDS connections |
| Storage autoscaling | RDS automatically increases storage when usage exceeds 90% of current allocation |
| RTO / RPO | Recovery Time Objective (time to restore) / Recovery Point Objective (maximum data loss) |

## 5. Architecture and working principles

```mermaid
%% C17-D09 — RDS Multi-AZ topology with read replica and parameter group
flowchart TD
    App["App Tier\nEC2 / ECS\n(private subnet)"]
    PG["Parameter Group\nbrewbase-pg\nmax_connections=200"]
    SubnetGroup["DB Subnet Group\ndata-a (ap-south-1a)\ndata-b (ap-south-1b)"]
    Primary["RDS Primary\nPostgreSQL 15\ndb.t3.micro\nap-south-1a"]
    Standby["RDS Standby\n(Multi-AZ)\nap-south-1b\nSynchronous"]
    ReadReplica["Read Replica\nPostgreSQL 15\nap-south-1b"]
    S3Backup["S3 Automated Backups\n7-day retention"]

    App -->|":5432 write"| Primary
    App -->|":5432 read"| ReadReplica
    PG -->|"applies to"| Primary
    SubnetGroup --> Primary
    SubnetGroup --> Standby
    Primary -->|"synchronous"| Standby
    Primary -->|"async"| ReadReplica
    Primary -->|"daily snapshot"| S3Backup
    Standby -->|"failover ~60s"| Primary
```

## 6. Real-world engineering examples

**Multi-AZ failover during OS patching**: RDS applies OS patches to the standby first, then fails over (promotes standby to primary) with ~60 seconds of downtime. The application connects using the RDS endpoint (which always points to the current primary), so after the failover, new connections go to the new primary automatically. The old primary becomes the new standby and receives the patch. Total downtime: ~60 seconds, within Brewbase's maintenance window.

**Read replica for analytics offload**: The Brewbase Python worker generates daily sales reports by querying the orders and inventory tables with complex JOIN queries that take 30–60 seconds. Running these on the primary would impact production API response times. By pointing the Python worker at the read replica endpoint, analytics queries run on a separate instance, eliminating resource contention on the primary.

## 7. Technical demonstration

```bash
# 1. Create the DB subnet group
aws rds create-db-subnet-group \
  --db-subnet-group-name brewbase-db-subnets \
  --db-subnet-group-description "Brewbase database subnets" \
  --subnet-ids $DATA_A $DATA_B \
  --profile brewbase-lab

# 2. Create a custom parameter group for PostgreSQL 15
aws rds create-db-parameter-group \
  --db-parameter-group-name brewbase-pg15 \
  --db-parameter-group-family postgres15 \
  --description "Brewbase PostgreSQL 15 parameters" \
  --profile brewbase-lab

# Apply custom parameters
aws rds modify-db-parameter-group \
  --db-parameter-group-name brewbase-pg15 \
  --parameters \
    "ParameterName=max_connections,ParameterValue=200,ApplyMethod=pending-reboot" \
    "ParameterName=log_min_duration_statement,ParameterValue=1000,ApplyMethod=immediate" \
    "ParameterName=rds.force_ssl,ParameterValue=1,ApplyMethod=pending-reboot" \
  --profile brewbase-lab

# 3. Create the RDS instance with Multi-AZ
aws rds create-db-instance \
  --db-instance-identifier brewbase-pg \
  --db-instance-class db.t3.micro \
  --engine postgres \
  --engine-version 15.4 \
  --master-username brewbaseadmin \
  --master-user-password "$(openssl rand -base64 20)" \
  --db-name brewbase \
  --db-subnet-group-name brewbase-db-subnets \
  --vpc-security-group-ids $SG_DB \
  --db-parameter-group-name brewbase-pg15 \
  --multi-az \
  --storage-type gp3 \
  --allocated-storage 20 \
  --max-allocated-storage 100 \
  --storage-encrypted \
  --backup-retention-period 7 \
  --no-publicly-accessible \
  --deletion-protection \
  --profile brewbase-lab

echo "RDS instance creation started (5-10 minutes)..."
aws rds wait db-instance-available --db-instance-identifier brewbase-pg --profile brewbase-lab
echo "RDS ready"

# Get the endpoint
aws rds describe-db-instances --db-instance-identifier brewbase-pg \
  --query 'DBInstances[0].{Endpoint:Endpoint.Address,Port:Endpoint.Port,Status:DBInstanceStatus}' \
  --profile brewbase-lab

# 4. Create a read replica
aws rds create-db-instance-read-replica \
  --db-instance-identifier brewbase-pg-replica \
  --source-db-instance-identifier brewbase-pg \
  --db-instance-class db.t3.micro \
  --profile brewbase-lab

echo "Read replica creation started..."
```

## 8. Hands-on lab

See [LAB18 — Create the Brewbase RDS PostgreSQL instance with Multi-AZ](../labs/LAB18_Create_the_Brewbase_RDS_instance/README.md) for the full instructions.

Lab summary:
- Create the DB subnet group using data subnets from LAB06
- Create a custom parameter group with tuned `max_connections` and slow query logging
- Create a Multi-AZ PostgreSQL 15 instance with encrypted storage and 7-day backup retention
- Get the endpoint and connect via SSM + psql
- Take a manual snapshot before simulating a failover

## 9. Common mistakes and troubleshooting
- **Using the same AZ for both primary and standby**: the DB subnet group must include subnets in at least two AZs. If you only specify one AZ's subnet, RDS cannot place the Multi-AZ standby, and the instance creation fails or Multi-AZ is not actually active.
- **Connecting to the instance's AZ-specific hostname instead of the endpoint**: RDS provides one endpoint (e.g., `brewbase-pg.xxxxxxx.ap-south-1.rds.amazonaws.com`) that always resolves to the current primary. If you hardcode the AZ-specific hostname of the primary, your application does not reconnect to the new primary after a Multi-AZ failover.
- **Not enabling deletion protection on production**: without `--deletion-protection`, a junior developer or a runaway automation can call `DeleteDBInstance` and delete the production database. Enable deletion protection; it must be explicitly disabled before deletion is allowed.
- **Not storing the master password in Secrets Manager**: the master user password is set once at creation. If you lose it, you can reset it via the console/API, but applications need the new password immediately. Use Secrets Manager with automatic rotation from the start.
- **Parameter group static parameters require a reboot**: changes to static parameters (`max_connections`, `rds.force_ssl`) only take effect after the next reboot. Dynamic parameters take effect immediately. After applying static parameter changes, schedule a maintenance window for the reboot.

## 10. Best practices

- **Always enable Multi-AZ for production RDS instances**: the additional cost (doubles the instance price) is justified by the automatic failover in ~60 seconds and protection against AZ failures. Single-AZ RDS in production is a risk; AZ failure means hours of downtime.
- **Store master credentials in Secrets Manager with auto-rotation**: create the RDS instance with a Secrets Manager-managed master password (`--manage-master-user-password`). Secrets Manager rotates the password every 30 days automatically.
- **Enable storage autoscaling with a reasonable maximum**: set `--max-allocated-storage 100` (or higher) on production instances. Without it, a full disk causes the database to become read-only, impacting all writes.
- **Use parameter groups to enforce SSL**: set `rds.force_ssl=1` in the parameter group so all connections require TLS. Without this, applications can connect unencrypted even if the instance supports TLS.
- **Enable Enhanced Monitoring and Performance Insights**: Enhanced Monitoring provides OS-level metrics at 1-second granularity (useful for identifying disk or memory bottlenecks). Performance Insights identifies the top SQL queries contributing to database load, helping diagnose N+1 query issues.

## 11. Knowledge check

1. **What is the difference between Multi-AZ and a read replica? Can you read from the Multi-AZ standby?**

<details><summary>Answer</summary>
Multi-AZ provides high availability via synchronous replication to a standby in a different AZ. The standby is not readable — it is kept in sync solely for failover. If the primary fails, RDS promotes the standby to primary in ~60 seconds, with zero data loss (synchronous replication). A read replica is an asynchronously replicated, readable copy. It can be queried for analytics and reporting, reducing load on the primary. Read replicas are for read scaling; Multi-AZ is for HA. They serve different purposes and can be used together.
</details>

2. **What is the RTO and RPO of RDS with Multi-AZ and 7-day automated backup retention?**

<details><summary>Answer</summary>
RTO ≈ 60 seconds (Multi-AZ failover time). The standby is promoted automatically; no manual intervention is needed. RPO ≈ 0 seconds (Multi-AZ is synchronous — the transaction must be committed on both primary and standby before it is confirmed to the application, so no transactions are lost on failover). With 7-day backup retention, PITR allows restoration to any second within the past 7 days — useful for recovering from logical errors (accidental DELETE) where failover is not relevant (the error is replicated to the standby too).
</details>

3. **What is a static parameter in a parameter group? Give an example.**

<details><summary>Answer</summary>
A static parameter requires a database engine restart (reboot of the RDS instance) to take effect. Example: `max_connections` — PostgreSQL allocates shared memory structures based on this value at startup; changing it requires a restart. In contrast, dynamic parameters like `log_min_duration_statement` can be changed on a running instance and take effect immediately with `ApplyMethod=immediate`. After modifying static parameters, the instance shows `pending-reboot` until it is rebooted during a maintenance window.
</details>

4. **What is Point-in-Time Recovery (PITR), and when would you use it instead of restoring from a snapshot?**

<details><summary>Answer</summary>
PITR allows you to restore the database to any second within the backup retention window (1–35 days) using the combination of daily automated snapshots and transaction logs. You would use PITR when you need to recover from a logical error at a specific time — for example, if a developer accidentally deleted rows at 14:32:15 UTC, you restore to 14:32:00 UTC (one minute before) to recover the deleted data. A snapshot restore only gives you the state at the snapshot time (usually the previous midnight), which may lose hours of transactions.
</details>

5. **How does RDS IAM database authentication work, and what are its advantages?**

<details><summary>Answer</summary>
With IAM DB authentication, the application calls `rds:GenerateDbAuthToken` to get a temporary token (valid 15 minutes), then connects to the database using the IAM username and the token as the password. The database validates the token against IAM. Advantages: no long-lived passwords to store or rotate; tokens expire automatically every 15 minutes; IAM policies control who can generate tokens; CloudTrail logs every `GenerateDbAuthToken` call. Requires the `rds.force_ssl` parameter (token validation requires TLS) and an IAM policy granting `rds-db:connect` on the specific database resource ARN.
</details>

6. **What happens to automated backups when you delete an RDS instance with `DeleteDBInstance`?**

<details><summary>Answer</summary>
By default, all automated backups are deleted when the instance is deleted. To retain them, pass `--no-skip-final-snapshot` and specify a `--final-db-snapshot-identifier` — this creates one final snapshot before deletion. You can also set `--no-delete-automated-backups` (supported on some database engines) to retain automated backups for the remaining retention period. Manual snapshots are never automatically deleted when the instance is deleted — they persist until explicitly removed. For production, deletion protection prevents accidental deletion entirely.
</details>

7. **How does RDS storage autoscaling work, and what is the trigger threshold?**

<details><summary>Answer</summary>
When enabled, RDS monitors storage utilization. When free storage falls below 10% of the total allocated storage for at least 5 minutes, RDS automatically increases the storage by the larger of 10 GB or 10% of the current storage, up to the specified maximum (`--max-allocated-storage`). Storage scaling is online for most engines (gp3, io1) — no downtime. Only scale-up is automatic; RDS never reduces storage automatically. Set `--max-allocated-storage` to a reasonable limit (e.g., 5× the initial allocation) to prevent unbounded storage costs from runaway data growth.
</details>

8. **A read replica falls 30 minutes behind the primary. What metric would you check, and what are the likely causes?**

<details><summary>Answer</summary>
Check the `ReplicaLag` metric in CloudWatch (`AWS/RDS` namespace, `DBInstanceIdentifier` = replica instance ID). `ReplicaLag` is the number of seconds the replica is behind the primary. Likely causes: (1) **Write-heavy primary** — the replica cannot replay WAL (write-ahead log) records fast enough; scale up the replica's instance class. (2) **Long-running queries on the replica** — a slow analytics query blocks WAL replay; use query timeouts or run analytics in separate sessions. (3) **Network latency** (for cross-region replicas) — replication uses the inter-region network; latency introduces lag. (4) **I/O bottleneck on replica** — insufficient IOPS; increase `iops` or switch to `io2`.
</details>

## 12. Practical assignment

1. Create a DB subnet group using the two data subnets from LAB06
2. Create a parameter group `brewbase-pg15` for `postgres15` with `log_min_duration_statement=1000` and `rds.force_ssl=1`
3. Create a Multi-AZ `db.t3.micro` PostgreSQL 15 instance with encrypted storage, 7-day backup retention, and deletion protection
4. Connect via SSM Session Manager + psql and verify the database is accessible
5. Take a manual snapshot named `brewbase-pre-upgrade`

## 13. Lesson summary

- Multi-AZ = synchronous standby for HA (failover ~60s, RPO=0); read replicas = async readable copies for read scaling
- Always use the RDS endpoint (not an AZ-specific hostname) so failover is transparent to the application
- Enable deletion protection, storage autoscaling, and Secrets Manager-managed credentials on all production instances
- Static parameter group changes require a reboot; dynamic changes take effect immediately
- PITR (seconds granularity) complements snapshots (daily) for recovery from logical errors

## 14. Further learning

- [RDS for PostgreSQL User Guide](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_PostgreSQL.html)
- [Multi-AZ Deployments](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Concepts.MultiAZ.html) — Failover mechanics and synchronous replication
- [RDS Read Replicas](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_ReadRepl.html) — Creation, promotion, cross-region replication
- [IAM Database Authentication](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/UsingWithRDS.IAMDBAuth.html) — Token generation, IAM policy, SSL requirement
- [RDS Parameter Groups](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_WorkingWithParamGroups.html) — Static vs dynamic, applying changes
