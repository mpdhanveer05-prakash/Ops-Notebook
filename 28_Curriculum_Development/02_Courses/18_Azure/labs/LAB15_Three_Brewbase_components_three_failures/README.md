# LAB15 — Three Brewbase components, three failures

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L15  
**Tier:** cloud-free  
**Estimated time:** 90 minutes

## Objective

A setup script injects three failures: a broken `/etc/fstab` UUID on the VM's data disk, a missing RBAC role on a storage account, and a PostgreSQL Flexible Server with public access disabled but no private endpoint. Diagnose and fix each.

## Prerequisites

- Completed LAB11 (VM with Bastion), LAB12 (storage account), LAB14 (PostgreSQL)
- Run the fault-injection script (see Step 1)

## Injected faults

| # | Component | Fault |
|---|-----------|-------|
| 1 | VM | `/etc/fstab` references old UUID after disk replacement |
| 2 | Storage | Managed identity missing `Storage Blob Data Reader` |
| 3 | PostgreSQL | Public access disabled; no private endpoint or DNS link |

## Steps

### 1. Run the fault-injection script

```bash
bash setup-lab15.sh
# Script replaces the data disk UUID in /etc/fstab with a non-existent UUID,
# removes the storage RBAC assignment, and disables PostgreSQL public access.
```

### 2. Fix fault 1 — broken fstab

```bash
# Connect via serial console (not SSH — VM may not have networking yet):
az serial-console connect \
  --resource-group brewbase-dev-app-rg --name brewbase-dev-app-vm01
# From the serial console:
# sudo blkid /dev/sdc
# → UUID="new-uuid-here"
# sudo sed -i 's/<old-uuid>/new-uuid-here/' /etc/fstab
# sudo mount -a
# df -h | grep /data  # verify mount
```

### 3. Fix fault 2 — missing storage RBAC

```bash
MI_OID=$(az vm identity show \
  --resource-group brewbase-dev-app-rg --name brewbase-dev-app-vm01 \
  --query principalId -o tsv)
ACCT=$(az storage account list --resource-group brewbase-dev-data-rg \
  --query "[0].name" -o tsv)
az role assignment create \
  --assignee $MI_OID \
  --role "Storage Blob Data Reader" \
  --scope $(az storage account show --name $ACCT \
    --resource-group brewbase-dev-data-rg --query id -o tsv)
# Verify: az storage blob download from VM should now succeed
```

### 4. Fix fault 3 — PostgreSQL unreachable

```bash
# Check if public access is disabled and no private endpoint exists:
az postgres flexible-server show \
  --resource-group brewbase-dev-data-rg --name brewbase-dev-pg \
  --query "network.publicNetworkAccess" -o tsv
# If "Disabled" and no private endpoint: re-enable public access for the lab
az postgres flexible-server update \
  --resource-group brewbase-dev-data-rg --name brewbase-dev-pg \
  --public-access Enabled
# In production: use a private endpoint instead
```

## Verification

- `/data` mounted: `df -h | grep /data` shows the mount
- Storage blob download from VM succeeds
- `psql` connection to PostgreSQL returns a prompt

## Clean up

```bash
az group delete --name brewbase-dev-app-rg --yes --no-wait
az group delete --name brewbase-dev-data-rg --yes --no-wait
```
