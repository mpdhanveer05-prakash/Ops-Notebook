---
lesson: C18-L14
type: solution
---

# L14 Solution — Deploying PostgreSQL Flexible Server for Brewbase

```bash
RG="brewbase-dev-data-rg"
LOC="eastus"
PG="brewbase-dev-pg"
ADMIN="brewbaseadmin"

# 1. Create zone-redundant PostgreSQL Flexible Server
az postgres flexible-server create \
  --resource-group $RG \
  --name $PG \
  --location $LOC \
  --version 16 \
  --tier GeneralPurpose \
  --sku-name Standard_D4s_v3 \
  --storage-size 128 \
  --high-availability ZoneRedundant \
  --zone 1 \
  --standby-zone 2 \
  --admin-user $ADMIN \
  --admin-password "$(openssl rand -base64 24)" \
  --vnet brewbase-dev-vnet \
  --vnet-resource-group brewbase-dev-network-rg \
  --subnet data-subnet \
  --private-dns-zone "brewbase-dev-pg.private.postgres.database.azure.com" \
  --backup-retention 14

# 2. Enable PgBouncer
az postgres flexible-server parameter set \
  --resource-group $RG \
  --server-name $PG \
  --name pgbouncer.enabled \
  --value on

# 3. Add Entra admin
az postgres flexible-server ad-admin create \
  --resource-group $RG \
  --server-name $PG \
  --display-name "brewbase-db-admins" \
  --object-id $(az ad group show --group brewbase-db-admins --query id -o tsv)

# 4. Connect to the server via the app VM using Entra token (password-less)
# From inside the app VM:
# export PGPASSWORD=$(az account get-access-token \
#   --resource-type oss-rdbms --query accessToken -o tsv)
# psql "host=brewbase-dev-pg.postgres.database.azure.com \
#   port=6432 dbname=brewbase user=<entra-user>@brewbase-dev-pg sslmode=require"

# 5. Test PITR to a new server (DR drill)
RESTORE_TIME=$(date -u -d "-30 minutes" '+%Y-%m-%dT%H:%M:%SZ')
az postgres flexible-server restore \
  --resource-group $RG \
  --name brewbase-dev-pg-restore \
  --source-server $PG \
  --restore-time "$RESTORE_TIME"
```
