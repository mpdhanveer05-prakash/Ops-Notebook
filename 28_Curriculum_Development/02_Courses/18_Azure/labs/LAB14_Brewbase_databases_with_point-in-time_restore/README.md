# LAB14 — Brewbase databases with point-in-time restore

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L14  
**Tier:** cloud-free  
**Estimated time:** 90 minutes

## Objective

Deploy a PostgreSQL Flexible Server with zone-redundant HA, enable PgBouncer, create the `brewbase` database, write a test record, then perform a point-in-time restore to a new server and verify the record exists in the restored server.

## Prerequisites

- Completed LAB06 (`brewbase-dev-vnet` with `data-subnet`)
- Private DNS zone `brewbase-dev-pg.private.postgres.database.azure.com` (or create in step 2)

## Steps

### 1. Create the resource group

```bash
RG="brewbase-dev-data-rg"
LOC="eastus"
PG="brewbase-dev-pg"
ADMIN="brewbaseadmin"
PASS="$(openssl rand -base64 24)"
echo "Save this password: $PASS"

az group create --name $RG --location $LOC --tags env=dev project=brewbase
```

### 2. Deploy PostgreSQL Flexible Server with zone-redundant HA

```bash
az postgres flexible-server create \
  --resource-group $RG --name $PG --location $LOC \
  --version 16 --tier GeneralPurpose --sku-name Standard_D2s_v3 \
  --storage-size 32 \
  --high-availability ZoneRedundant --zone 1 --standby-zone 2 \
  --admin-user $ADMIN --admin-password "$PASS" \
  --vnet brewbase-dev-vnet \
  --vnet-resource-group brewbase-dev-network-rg \
  --subnet data-subnet \
  --private-dns-zone "${PG}.private.postgres.database.azure.com" \
  --backup-retention 7
```

### 3. Enable PgBouncer

```bash
az postgres flexible-server parameter set \
  --resource-group $RG --server-name $PG \
  --name pgbouncer.enabled --value on
```

### 4. Create the brewbase database and a test record

```bash
# Connect via psql (from a VM in the VNet or Cloud Shell with VPN):
# PGPASSWORD=$PASS psql -h ${PG}.postgres.database.azure.com -U $ADMIN -d postgres
# Then:
# CREATE DATABASE brewbase;
# \c brewbase
# CREATE TABLE pitr_test (id serial PRIMARY KEY, note text, created_at timestamptz DEFAULT now());
# INSERT INTO pitr_test (note) VALUES ('before restore checkpoint');
# SELECT * FROM pitr_test;
# Note the timestamp of this record.
```

### 5. Perform a point-in-time restore

```bash
# Wait at least 5 minutes after inserting the record
RESTORE_TIME=$(date -u -d "+5 minutes" '+%Y-%m-%dT%H:%M:%SZ')
az postgres flexible-server restore \
  --resource-group $RG --name "${PG}-restore" \
  --source-server $PG --restore-time "$RESTORE_TIME"

# After restore completes (5-15 minutes): connect and verify the record
# PGPASSWORD=$PASS psql -h ${PG}-restore.postgres.database.azure.com -U $ADMIN -d brewbase
# SELECT * FROM pitr_test;
# Expected: the row inserted before the restore time
```

## Verification

- PostgreSQL shows `highAvailability.mode = ZoneRedundant` and `state = Ready`
- PgBouncer enabled: `az postgres flexible-server parameter show --server-name $PG --name pgbouncer.enabled --query value`
- Restore succeeds and test record exists in `brewbase.pitr_test`

## Clean up

```bash
az group delete --name $RG --yes --no-wait
```
