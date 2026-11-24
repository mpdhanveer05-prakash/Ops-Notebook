---
lesson: C18-L15
type: solution
---

# L15 Solution — Diagnosing and fixing Brewbase boot and storage faults

```bash
RG="brewbase-dev-app-rg"
VM="brewbase-dev-app-vm01"

# FAULT 1: VM will not boot — check serial console output
az serial-console connect \
  --resource-group $RG \
  --name $VM
# In the serial console: check for kernel panic messages, systemd failures,
# or fstab mount errors like "dependency failed" for /data

# FAULT 2: /data not mounted after disk replacement — fix fstab UUID
# From inside the VM via Bastion:
# sudo blkid /dev/sdc
# → /dev/sdc: UUID="new-uuid-here" TYPE="ext4"
# sudo nano /etc/fstab
# Replace the old UUID line with:
# UUID=new-uuid-here  /data  ext4  defaults,nofail  0  2
# sudo mount -a
# Verify: df -h | grep /data

# FAULT 3: Storage 403 — add VM subnet to storage account network rules
ACCT="brewbasedatastorage"
az storage account network-rule add \
  --resource-group brewbase-dev-data-rg \
  --account-name $ACCT \
  --vnet-name brewbase-dev-vnet \
  --subnet app-subnet

# Verify: attempt blob download from VM (should now succeed)
az storage blob download \
  --account-name $ACCT \
  --container-name order-attachments \
  --name test.txt \
  --file /tmp/test.txt \
  --auth-mode login

# FAULT 4: PostgreSQL 403/auth — verify firewall and private endpoint
PG="brewbase-dev-pg"
# Check if public network access is disabled (expected for private endpoint setup)
az postgres flexible-server show \
  --resource-group brewbase-dev-data-rg \
  --name $PG \
  --query network -o json

# Check private endpoint connection state
az network private-endpoint-connection list \
  --resource-group brewbase-dev-data-rg \
  --name $PG \
  --type Microsoft.DBforPostgreSQL/flexibleServers \
  --query "[].privateLinkServiceConnectionState.status" -o tsv
# Expected: "Approved"
```
