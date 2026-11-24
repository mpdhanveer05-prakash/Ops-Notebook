---
id: C18-L14
title: "Azure SQL Database and Azure Database for PostgreSQL"
course: C18
module: C18-M3
lesson_number: 14
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Brewbase's inventory-api uses SQL Server on-premises today; the orders-api and worker use PostgreSQL. Azure provides managed versions of both: Azure SQL Database (SQL Server) and Azure Database for PostgreSQL — Flexible Server. This lesson covers the choice between single-server and flexible-server architectures, high availability options (zone-redundant standby), read replicas, point-in-time restore, and the connection string patterns that work with managed identities.

## 2. Prerequisites

- Completed L08 (private DNS, private endpoint pattern), L13 (Key Vault for the DB password)
- Contributor on `data-rg`

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create a PostgreSQL Flexible Server with zone-redundant HA
2. Configure a private endpoint and DNS zone for PostgreSQL
3. Enable Microsoft Entra authentication and connect with a managed identity
4. Set up point-in-time restore and verify the backup schedule
5. Explain when to use read replicas vs. connection pooling (PgBouncer)

## 4. Conceptual explanation

### PostgreSQL Flexible Server tiers

| Compute tier | vCores | Use case |
|---|---|---|
| Burstable B | 1-2 | Dev/test |
| General Purpose D | 2-96 | Most workloads |
| Memory Optimised E | 2-96 | High-memory query loads |

Brewbase dev uses `Standard_B1ms` (1 vCPU, 2 GB). Production uses `Standard_D4s_v3`.

### High availability options

| HA mode | Description | Failover time |
|---|---|---|
| None | Single server; no automatic failover | N/A |
| Same-zone standby | Hot standby in the same AZ | ~60 seconds |
| Zone-redundant standby | Standby in a different AZ | ~60-120 seconds |

Production Brewbase uses zone-redundant standby.

### Authentication

PostgreSQL Flexible Server supports:
- **Password authentication** — admin password from Key Vault
- **Entra ID authentication** — a managed identity or Entra user maps to a PostgreSQL role; no password needed in the app

Connecting with Entra ID: the app requests a token from IMDS (`169.254.169.254`) and passes it as the password in the connection string.

### Connection pooling

PostgreSQL has a fixed max_connections limit. High-concurrency apps exhaust connections quickly. Options:
- **PgBouncer** (built into Flexible Server) — transaction-mode pooling; no changes to app code
- **Azure Database for PostgreSQL** PgBouncer port: 5432 → app; built-in PgBouncer: `6432`

### Azure SQL Database comparison

| Feature | PostgreSQL Flexible | Azure SQL Database |
|---|---|---|
| Engine | PostgreSQL 14/15/16 | SQL Server 2022 |
| HA | Zone-redundant standby | Availability group replica |
| Serverless | No | Yes (auto-pause) |
| Hyperscale | No | Yes (read scale-out) |

## 5. Architecture and working principles

```mermaid
%% C18-D08 — Azure SQL and PostgreSQL HA and DR options
graph TD
    OrdersApp[orders-api\nContainer App] --> PGBouncer[PgBouncer port 6432\nFlexible Server]
    WorkerApp[Brewbase worker] --> PGBouncer
    PGBouncer --> Primary[PostgreSQL Primary\nAZ1 10.10.3.10]
    Primary -->|sync replication| Standby[PostgreSQL Standby\nAZ2 10.10.3.11]
    Primary -->|async| ReadReplica[Read Replica\nAZ3 — reports]
    Primary -->|automatic backup| Backup[7-day PITR backup]
    PE[Private endpoint\ndata-subnet] --> Primary
```

## 6. Real-world engineering examples

**Connection exhaustion:** A Node.js API deployed with 50 Fargate tasks each opening a persistent pool of 10 connections hit the PostgreSQL 500-connection limit. Enabling PgBouncer on port 6432 multiplexed 500 app connections into 20 actual server connections, eliminating `too many connections` errors.

**Point-in-time restore after bad migration:** A developer ran a data migration script that accidentally truncated 200,000 rows. The PostgreSQL Flexible Server's 7-day PITR restored the database to 5 minutes before the script ran. The restore target was a new server; connection strings were updated after validation.

**Brewbase context:** PostgreSQL Flexible Server with zone-redundant HA, PgBouncer on port 6432, and Entra ID authentication for the managed identities. The password in Key Vault is for initial admin access only.

## 7. Technical demonstration

```bash
RG="brewbase-dev-data-rg"
LOC="eastus"
KV_NAME=$(az keyvault list --resource-group $RG --query "[0].name" -o tsv)
DB_PASS=$(az keyvault secret show --name db-password --vault-name $KV_NAME --query value -o tsv)

# 1. Create PostgreSQL Flexible Server
az postgres flexible-server create \
  --name brewbase-dev-pg \
  --resource-group $RG \
  --location $LOC \
  --sku-name Standard_B1ms \
  --tier Burstable \
  --version 16 \
  --storage-size 32 \
  --admin-user brewbaseadmin \
  --admin-password "$DB_PASS" \
  --high-availability Disabled \
  --public-access none \
  --tags env=dev team=data project=brewbase

# 2. Create private endpoint for PostgreSQL
PG_ID=$(az postgres flexible-server show \
  --name brewbase-dev-pg --resource-group $RG --query id -o tsv)

az network private-endpoint create \
  --name brewbase-pg-pe \
  --resource-group brewbase-dev-network-rg \
  --vnet-name brewbase-dev-vnet \
  --subnet data-subnet \
  --private-connection-resource-id $PG_ID \
  --group-id postgresqlServer \
  --connection-name brewbase-pg-connection \
  --location $LOC

# 3. Create private DNS zone for PostgreSQL
az network private-dns zone create \
  --resource-group brewbase-dev-network-rg \
  --name "privatelink.postgres.database.azure.com"
az network private-dns link vnet create \
  --resource-group brewbase-dev-network-rg \
  --zone-name "privatelink.postgres.database.azure.com" \
  --name link-dev-pg \
  --virtual-network brewbase-dev-vnet \
  --registration-enabled false

# 4. Create DNS zone group for the endpoint
az network private-endpoint dns-zone-group create \
  --resource-group brewbase-dev-network-rg \
  --endpoint-name brewbase-pg-pe \
  --name default \
  --private-dns-zone "privatelink.postgres.database.azure.com" \
  --zone-name "privatelink.postgres.database.azure.com"

# 5. Create the Brewbase database
az postgres flexible-server db create \
  --server-name brewbase-dev-pg \
  --resource-group $RG \
  --database-name brewbase

# 6. Enable Entra ID authentication (add admin)
MY_UPN=$(az ad signed-in-user show --query userPrincipalName -o tsv)
az postgres flexible-server ad-admin create \
  --server-name brewbase-dev-pg \
  --resource-group $RG \
  --display-name "$MY_UPN" \
  --object-id $(az ad signed-in-user show --query id -o tsv) \
  --type User

# 7. Check backup retention (default: 7 days)
az postgres flexible-server show \
  --name brewbase-dev-pg --resource-group $RG \
  --query "{backupRetention:backup.backupRetentionDays,geo:backup.geoRedundantBackup}" -o table
```

## 8. Hands-on lab

See [labs/LAB14_Brewbase_databases_with_point-in-time_restore/README.md](../labs/LAB14_Brewbase_databases_with_point-in-time_restore/README.md).

**Goal:** Create the PostgreSQL Flexible Server with private endpoint, enable Entra authentication, create the Brewbase database, and perform a point-in-time restore to a new server.

**Success criteria:**
- `psql -h brewbase-dev-pg.privatelink.postgres.database.azure.com -U brewbaseadmin brewbase` connects from inside the VNet
- PITR creates a new server: `az postgres flexible-server show --name brewbase-dev-pg-restore`
- Entra admin set: `az postgres flexible-server ad-admin list`

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Public access on PostgreSQL | Firewall allows internet | Use `--public-access none` and private endpoint |
| Wrong PostgreSQL private endpoint group ID | "Resource not found" | Group ID for Flexible Server is `postgresqlServer` (not `postgres`) |
| PgBouncer not enabled | App exhausts connections | Enable: `az postgres flexible-server update --pgbouncer-enabled true` |
| Entra admin not set | Cannot connect with MI | `az postgres flexible-server ad-admin create` for the MI |
| PITR target time before backup window | Restore fails | PITR is available from 5 minutes after creation |

## 10. Best practices

1. **Zone-redundant HA for production** — failover to a standby in a different AZ is automatic and takes ~60-120 seconds.
2. **Enable PgBouncer** — Flexible Server's built-in PgBouncer eliminates connection exhaustion; use port 6432 from the app.
3. **Entra ID authentication for apps** — managed identities use short-lived tokens; no rotation needed.
4. **7-day PITR minimum; 35 days for critical databases** — test PITR quarterly; a restore you have never tested will fail when you need it.
5. **Separate read replica for reporting** — heavy analytical queries on the primary cause latency spikes for OLTP traffic; route reports to a read replica.

## 11. Knowledge check

1. PgBouncer in PostgreSQL Flexible Server is available on port:
   a) 5432  b) 5433  c) 6432  d) 3306

2. Zone-redundant HA in PostgreSQL Flexible Server means:
   a) The database is replicated across two regions  b) A hot standby exists in a different availability zone  c) Read replicas are created in every zone  d) Backups are stored in a secondary region

3. Point-in-time restore creates:
   a) The same server with data rolled back  b) A new server with data at the specified point in time  c) A snapshot of the current data  d) A read replica at the restore point

4. The recommended authentication method for Brewbase's managed identity to connect to PostgreSQL is:
   a) Admin password from Key Vault  b) Service principal client secret  c) Entra ID token passed as the PostgreSQL password  d) IP-based allowlist

**Answers:** 1-c, 2-b, 3-b, 4-c

## 12. Practical assignment

1. Enable zone-redundant HA on `brewbase-dev-pg` and observe the standby server appear in the Portal (or via CLI).
2. Create a read replica of `brewbase-dev-pg` and connect to it with a read-only user.
3. Perform a point-in-time restore to 10 minutes ago into a new server `brewbase-dev-pg-restore`, then delete it after verification.

## 13. Lesson summary

Azure Database for PostgreSQL Flexible Server provides a managed, HA-capable PostgreSQL 16 instance. Zone-redundant standby protects against AZ failures. PgBouncer on port 6432 handles connection pooling. Entra ID authentication lets managed identities connect without passwords. Point-in-time restore creates a new server at any moment within the retention window. Brewbase's PostgreSQL now lives in `data-subnet` via private endpoint, accessible only from within the VNet.

## 14. Further learning

- [PostgreSQL Flexible Server documentation](https://learn.microsoft.com/en-us/azure/postgresql/flexible-server/)
- [HA in PostgreSQL Flexible Server](https://learn.microsoft.com/en-us/azure/postgresql/flexible-server/concepts-high-availability)
- [Entra ID authentication for PostgreSQL](https://learn.microsoft.com/en-us/azure/postgresql/flexible-server/concepts-azure-ad-authentication)
- [Azure SQL Database overview](https://learn.microsoft.com/en-us/azure/azure-sql/database/sql-database-paas-overview)
