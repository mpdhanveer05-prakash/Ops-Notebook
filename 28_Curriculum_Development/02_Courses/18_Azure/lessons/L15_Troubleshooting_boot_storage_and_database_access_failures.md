---
id: C18-L15
title: "Troubleshooting: boot, storage and database access failures"
course: C18
module: C18-M3
lesson_number: 15
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Brewbase is down. The operations team reports three separate failures: a VM does not start, the frontend gets 403 errors fetching menu images, and the orders-api cannot insert into PostgreSQL. Each failure has a different cause in the same underlying Azure infrastructure. This lesson teaches how to diagnose boot failures using boot diagnostics and the serial console, storage 403s from RBAC and firewall mismatches, and database connection failures caused by DNS, firewall, and authentication settings.

## 2. Prerequisites

- Completed L11 (VMs, cloud-init, managed disks) and L14 (PostgreSQL Flexible Server, private endpoint)
- Contributor on `app-rg` and `data-rg`

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Access boot diagnostics and the serial console to diagnose a VM that does not boot
2. Fix a broken fstab that prevents a VM from mounting a data disk
3. Diagnose storage 403 errors from missing data roles, network firewall rules, and expired SAS tokens
4. Diagnose PostgreSQL connection failures from firewall rules, DNS, and Entra authentication settings
5. Write an evidence-based incident note for each failure

## 4. Conceptual explanation

### VM boot failure categories

| Category | Symptom | Tool |
|---|---|---|
| OS panic | VM stuck at GRUB or kernel panic screen | Boot diagnostics screenshot |
| Broken fstab | Drops to emergency shell | Serial console, Run Command |
| Cloud-init failure | First-boot configuration not applied | /var/log/cloud-init.log via Run Command |
| Disk detached | Mount fails; OS tries forever | Azure portal disk attachments |

### Storage 403 error reasons

| Error code / message | Cause |
|---|---|
| `AuthorizationPermissionMismatch` | No data-plane RBAC role (Contributor ≠ Storage Blob Data Reader) |
| `AuthorizationFailure` (network) | Storage account network rule blocks the source IP or subnet |
| `AuthenticationFailed` | Expired or invalid SAS token; wrong storage account key |
| `BlobAccessTierNotSupported` | Archive tier not rehydrated before access |

### Database login failure path

```
1. DNS: does the FQDN resolve to the private IP?
2. TCP: can the app connect on port 5432?
3. Authentication: is the Entra ID admin set? Is the right MI mapped to a role?
4. Network: does the PostgreSQL firewall allow the client IP?
```

## 5. Architecture and working principles

```mermaid
flowchart TD
    VM[Brewbase VM] --> BootDiag{Boot succeeds?}
    BootDiag -- No --> Serial[Serial console: check /etc/fstab]
    BootDiag -- Yes --> App[App running]
    App --> Storage{Storage 403?}
    Storage -- AuthorizationPermissionMismatch --> AddRole[Add Storage Blob Data Reader]
    Storage -- Network rule --> AddSubnet[Add subnet to storage firewall]
    Storage -- Expired SAS --> NewSAS[Generate new SAS or use MI]
    App --> DB{DB connect fails?}
    DB -- DNS returns public IP --> FixDNS[Link private DNS zone to VNet]
    DB -- TCP timeout --> FixNSG[Add NSG allow on 5432]
    DB -- Auth error --> FixAuth[Add Entra admin or grant MI role]
```

## 6. Real-world engineering examples

**Broken fstab after disk detach:** A developer detached a data disk from a VM while it was still referenced in `/etc/fstab` with no `nofail` option. The VM entered emergency mode on the next reboot, unable to mount the disk. The serial console showed the emergency prompt. The fix: attach the disk or add `nofail` to the fstab entry and reboot.

**Storage 403 from wrong role:** A team assigned `Contributor` to their Function app's managed identity and expected it could read Blob storage. `Contributor` is a control-plane role; it has no data-plane access. Adding `Storage Blob Data Reader` on the container resolved the 403.

**Brewbase context:** The broken lab for this lesson has three pre-introduced faults: a VM with a broken fstab, a storage account whose network rules do not include the app subnet, and a PostgreSQL server whose private DNS zone is not linked to the app VNet.

## 7. Technical demonstration

```bash
# BOOT DIAGNOSTICS: view last boot screenshot
az vm boot-diagnostics get-boot-log \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-web-vm01

# SERIAL CONSOLE: access from Azure Portal (VM → Help → Serial console)
# In the emergency shell:
# systemctl list-units --failed
# cat /etc/fstab
# mount -a   (to test without reboot)
# If disk missing: add nofail option
# sudo sed -i 's|UUID=xxxx /data|UUID=xxxx /data|' /etc/fstab
# Or add nofail:
# echo "UUID=xxxx /data ext4 defaults,nofail 0 2" | sudo tee -a /etc/fstab

# RUN COMMAND (when serial console is not reachable):
az vm run-command invoke \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-web-vm01 \
  --command-id RunShellScript \
  --scripts "cat /etc/fstab && df -h && systemctl list-units --failed"

# STORAGE 403 DIAGNOSIS
# Step 1: check RBAC on the storage account
az role assignment list \
  --scope "/subscriptions/$(az account show --query id -o tsv)/resourceGroups/brewbase-dev-data-rg/providers/Microsoft.Storage/storageAccounts/<sa>" \
  --query "[].{principal:principalName,role:roleDefinitionName}" -o table

# Step 2: check network rules
az storage account show \
  --name <sa> --resource-group brewbase-dev-data-rg \
  --query "networkRuleSet" -o json

# Fix: add subnet to network rules
az storage account network-rule add \
  --resource-group brewbase-dev-data-rg \
  --account-name <sa> \
  --vnet-name brewbase-dev-vnet \
  --subnet app-subnet

# POSTGRESQL DIAGNOSIS
# Step 1: DNS check from inside a VM
# nslookup brewbase-dev-pg.postgres.database.azure.com
# Should return 10.10.3.x; if public IP, DNS zone not linked

# Step 2: check private DNS zone links
az network private-dns link vnet list \
  --resource-group brewbase-dev-network-rg \
  --zone-name "privatelink.postgres.database.azure.com" -o table

# Fix: add missing VNet link
az network private-dns link vnet create \
  --resource-group brewbase-dev-network-rg \
  --zone-name "privatelink.postgres.database.azure.com" \
  --name link-app-vnet \
  --virtual-network brewbase-dev-vnet \
  --registration-enabled false

# Step 3: check Entra admin
az postgres flexible-server ad-admin list \
  --server-name brewbase-dev-pg \
  --resource-group brewbase-dev-data-rg -o table
```

## 8. Hands-on lab

See [labs/LAB15_Three_Brewbase_components_three_failures/README.md](../labs/LAB15_Three_Brewbase_components_three_failures/README.md).

**Goal:** Diagnose and fix three pre-introduced failures: a VM with a broken fstab, a storage account with a network rule blocking the app subnet, and a PostgreSQL server with a DNS zone not linked to the VNet.

**Success criteria:**
- VM boots and all services start: `az vm get-instance-view --name brewbase-dev-web-vm01 --query instanceView.statuses[1]` shows `running`
- Storage upload from VM succeeds: `az storage blob upload --auth-mode login`
- PostgreSQL connect from app subnet succeeds: `psql` returns connection prompt
- Incident note with fault, evidence, and fix for all three failures

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Adding control-plane role for storage access | 403 persists after adding Contributor | Add `Storage Blob Data Reader` or `Contributor` data role, not `Contributor` control role |
| Network rule added but no service endpoint | Storage still blocks subnet | Either use private endpoint or enable service endpoint on the subnet before adding network rule |
| DNS zone linked after the VM already cached the public IP | App still connects to public IP | Flush the DNS cache on the VM or wait for TTL expiry (60-300s) |
| Serial console not enabled | Cannot access emergency shell | Enable boot diagnostics with a managed storage account on the VM |
| fstab with `nofail` on wrong disk | Specific disk still blocks boot | Verify UUID matches with `blkid` and that `nofail` appears on the right line |

## 10. Best practices

1. **Always use `nofail` for data disks in fstab** — a missing disk at boot drops the VM to emergency mode; `nofail` lets the VM boot and log the mount failure instead.
2. **Enable boot diagnostics before first boot** — it is impossible to enable it on a VM that is stuck; create all VMs with `--boot-diagnostics-storage` or the managed storage option.
3. **Use managed identities instead of SAS tokens** — SAS tokens expire and are difficult to rotate; a managed identity requires no token management.
4. **Test network rules immediately after adding them** — storage firewall updates take up to 5 minutes to propagate; run a test upload immediately and again after 5 minutes if the first fails.
5. **Document every fix as an incident note** — the second time a DNS zone link is missing will be someone else's shift; a note with symptoms and fix reduces MTTR from 90 minutes to 10.

## 11. Knowledge check

1. A VM drops to an emergency shell on boot. The most likely cause is:
   a) A missing NSG rule  b) A broken fstab entry that cannot be mounted  c) The VM size is too small  d) The managed identity is not assigned

2. A storage 403 with error code `AuthorizationPermissionMismatch` means:
   a) The SAS token has expired  b) The network firewall is blocking the request  c) The caller has no data-plane RBAC role on the storage resource  d) The storage account is in a different subscription

3. The first diagnostic step when an app cannot connect to PostgreSQL is:
   a) Check the NSG rules  b) Restart the database  c) Run `nslookup` to verify DNS resolves to the private IP  d) Check the Entra admin setting

4. The serial console on an Azure VM requires:
   a) A public IP on the VM  b) Boot diagnostics enabled on the VM  c) An NSG rule allowing port 22  d) The VM to be in running state

**Answers:** 1-b, 2-c, 3-c, 4-b

## 12. Practical assignment

1. Intentionally add a broken fstab entry with no `nofail` to a dev VM, reboot it, diagnose with the serial console, fix it, and document the incident.
2. Add a Deny network rule to the Brewbase storage account blocking your current IP, verify the 403, then add your IP to the allowed list and verify access is restored.
3. Use `az vm run-command invoke` to retrieve the cloud-init log from a VM and identify whether cloud-init completed successfully on the last boot.

## 13. Lesson summary

Three common Azure infrastructure failures each have a specific diagnosis path. VM boot failures are diagnosed from boot diagnostics screenshots and the serial console; broken fstab entries are the most common cause. Storage 403 errors are either RBAC (control-plane role given instead of data role) or network rule (subnet or IP not in the allowlist). Database connection failures follow the DNS-then-network-then-auth sequence. All three failures are fixed with targeted, narrow changes and documented in an incident note.

## 14. Further learning

- [Azure Boot Diagnostics](https://learn.microsoft.com/en-us/azure/virtual-machines/boot-diagnostics)
- [Azure Serial Console for Linux](https://learn.microsoft.com/en-us/azure/virtual-machines/linux/serial-console)
- [Troubleshoot Azure Storage authorization failures](https://learn.microsoft.com/en-us/azure/storage/common/storage-auth-aad-app)
- [Troubleshoot connectivity to Azure Database for PostgreSQL](https://learn.microsoft.com/en-us/azure/postgresql/flexible-server/how-to-troubleshoot-common-connection-issues)
