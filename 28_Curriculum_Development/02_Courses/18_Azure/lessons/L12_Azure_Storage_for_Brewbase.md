---
id: C18-L12
title: "Azure Storage for Brewbase"
course: C18
module: C18-M3
lesson_number: 12
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 135
---

## 1. Lesson introduction

Azure Storage is the durable object store behind most Brewbase workloads: menu images in Blob, order logs in Blob append tier, inventory exports as CSV files, and pipeline artifacts. Understanding storage accounts, containers, access tiers, versioning, and SAS tokens is foundational. This lesson creates the Brewbase storage account, configures lifecycle management for cost control, and secures it with a private endpoint and Key Vault-managed keys.

## 2. Prerequisites

- Completed L08 (private endpoint and private DNS zone created)
- Contributor on `data-rg`

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create a storage account with appropriate redundancy for each environment
2. Create containers with the right access level (private, blob, container)
3. Configure a lifecycle management policy to move data to Cool and Archive tiers
4. Generate a SAS token with appropriate permissions and expiry
5. Enable versioning and soft-delete to protect against accidental overwrites

## 4. Conceptual explanation

### Storage account types

| Type | Use case |
|---|---|
| **StorageV2** (general-purpose v2) | Default; supports all services (Blob, Files, Queue, Table) |
| **BlockBlobStorage** | Premium block blobs; low-latency streaming |
| **FileStorage** | Premium Azure Files shares |

Brewbase uses **StorageV2** with Standard LRS (dev) and Standard ZRS (prod).

### Redundancy options

| SKU | Copies | Protection |
|---|---|---|
| LRS | 3 in one datacenter | Hardware failure |
| ZRS | 3 across zones | Zone failure |
| GRS | 6 (3 primary region + 3 secondary) | Region failure |
| GZRS | 6 (ZRS primary + LRS secondary) | Zone + region failure |

### Access tiers

| Tier | Storage cost | Access cost | Use case |
|---|---|---|---|
| **Hot** | High | Low | Frequently accessed (menu images) |
| **Cool** | Medium | Medium | Infrequently accessed (30-day-old logs) |
| **Cold** | Low | High | Rarely accessed (90-day-old reports) |
| **Archive** | Very low | Very high + rehydration time | Long-term retention (compliance) |

### SAS tokens

A Shared Access Signature grants time-limited, permission-scoped access to storage resources. Types:
- **Service SAS** — one service (Blob only), one container or object
- **Account SAS** — multiple services
- **User delegation SAS** — signed with Entra ID credentials; more secure

Always use user delegation SAS when possible.

## 5. Architecture and working principles

```mermaid
graph TD
    App[orders-api\nContainer App] -->|MI: Storage Blob Contributor| Container[menu-images container\nHot tier]
    Worker[Brewbase worker] -->|MI: Storage Blob Contributor| Logs[order-logs container\nCool after 30 days]
    Lifecycle[Lifecycle Policy] -->|30 days| Cool[Cool tier]
    Lifecycle -->|90 days| Archive[Archive tier]
    SA[Storage Account\nbrewabasedevstorage] --> Container
    SA --> Logs
    SA --> PE[Private endpoint\ndata-subnet]
    PE --> App
```

## 6. Real-world engineering examples

**Accidental public container:** A startup set a Blob container access to "Container" (public list + read). Menu images were public by design — but the same permissions applied to a debug-logs container that included PII. The fix: audit all containers with `az storage container list` and lock down any unexpected public access.

**Lifecycle policy cost savings:** A logistics company stored all shipment tracking events in Hot tier. After adding a lifecycle policy moving objects to Cool after 7 days and Archive after 90 days, their monthly storage bill dropped by 60 %.

**Brewbase context:** `menu-images` stays Hot (frequently accessed by the frontend). `order-logs` moves to Cool after 30 days and Archive after 90.

## 7. Technical demonstration

```bash
RG="brewbase-dev-data-rg"
LOC="eastus"

# 1. Create storage account
SA_NAME="brewbasedev$(openssl rand -hex 4)"
az storage account create \
  --name $SA_NAME --resource-group $RG \
  --location $LOC --sku Standard_LRS \
  --kind StorageV2 --access-tier Hot \
  --https-only true --min-tls-version TLS1_2 \
  --allow-blob-public-access false \
  --tags env=dev team=data project=brewbase

# 2. Enable versioning and soft-delete
az storage account blob-service-properties update \
  --account-name $SA_NAME --resource-group $RG \
  --enable-versioning true \
  --enable-delete-retention true --delete-retention-days 7 \
  --enable-container-delete-retention true \
  --container-delete-retention-days 7

# 3. Create containers
az storage container create --name menu-images   --account-name $SA_NAME
az storage container create --name order-logs    --account-name $SA_NAME
az storage container create --name pipeline-artifacts --account-name $SA_NAME

# 4. Lifecycle management policy
cat > /tmp/lifecycle.json << 'EOF'
{
  "rules": [{
    "name": "move-logs-to-cool-then-archive",
    "type": "Lifecycle",
    "definition": {
      "filters": {"blobTypes": ["blockBlob"], "prefixMatch": ["order-logs/"]},
      "actions": {
        "baseBlob": {
          "tierToCool": {"daysAfterModificationGreaterThan": 30},
          "tierToArchive": {"daysAfterModificationGreaterThan": 90}
        }
      }
    }
  }]
}
EOF
az storage account management-policy create \
  --account-name $SA_NAME --resource-group $RG \
  --policy @/tmp/lifecycle.json

# 5. Generate a user delegation SAS (requires login)
az storage blob generate-sas \
  --account-name $SA_NAME \
  --container-name menu-images \
  --name sample-image.jpg \
  --permissions r \
  --expiry $(date -u -d "+1 hour" +%Y-%m-%dT%H:%MZ) \
  --auth-mode login \
  --as-user
```

## 8. Hands-on lab

See [labs/LAB12_A_secure_versioned_menu-images_container/README.md](../labs/LAB12_A_secure_versioned_menu-images_container/README.md).

**Goal:** Create the Brewbase storage account with the three containers, enable versioning and soft-delete, configure the lifecycle policy, and test a user delegation SAS.

**Success criteria:**
- Storage account has `--allow-blob-public-access false`
- Versioning enabled: `az storage account blob-service-properties show` shows `isVersioningEnabled: true`
- Lifecycle policy exists: `az storage account management-policy show`
- User delegation SAS works for 1 hour then expires

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Account SAS instead of user delegation SAS | Key exposed; SAS cannot be revoked without regenerating key | Use `--auth-mode login --as-user` for user delegation SAS |
| Public blob access enabled | Any container can be made public | Set `--allow-blob-public-access false` at the account level |
| Lifecycle policy syntax error | `az: error: argument --policy` | Validate JSON with `python3 -m json.tool lifecycle.json` |
| SAS expiry too long | Broad time window for exploitation | 1 hour for ad-hoc access; use MI or RBAC for app access |
| Soft-delete not enabled | Deleted blobs unrecoverable | Enable before first data write |

## 10. Best practices

1. **Disable public blob access at the account level** — individual container access settings don't matter if account-level public access is off.
2. **Enable versioning + soft-delete from day one** — data recovery after an accidental overwrite or delete requires both.
3. **Use managed identity for app access** — assign `Storage Blob Data Contributor` to the app's MI; avoid SAS tokens in environment variables.
4. **Lifecycle policy on all log containers** — logs always grow; a policy that moves them to Cool and Archive prevents surprise storage bills.
5. **Store SAS tokens in Key Vault, not in app config** — if a SAS must be used, rotate it on a schedule and store it as a Key Vault secret.

## 11. Knowledge check

1. Which redundancy option protects against an availability zone failure?
   a) LRS  b) ZRS  c) GRS  d) RA-GRS

2. The Archive access tier is best for:
   a) Frequently accessed images  b) Real-time streaming  c) Compliance data accessed once per year  d) Database backups accessed daily

3. A user delegation SAS differs from an account SAS in that:
   a) It is signed with Entra ID credentials and can be revoked by revoking the user's access  b) It never expires  c) It allows write access to all containers  d) It is cheaper

4. Which setting prevents any container in a storage account from being made public?
   a) `--https-only true`  b) `--allow-blob-public-access false`  c) `--min-tls-version TLS1_2`  d) Private endpoint

**Answers:** 1-b, 2-c, 3-a, 4-b

## 12. Practical assignment

1. Upload a test file to the `menu-images` container, delete it, then recover it using soft-delete.
2. Create a second lifecycle rule that deletes blobs in `pipeline-artifacts` older than 180 days.
3. Assign `Storage Blob Data Reader` to the `brewbase-dev-worker-mi` managed identity on the `order-logs` container (not the whole account).

## 13. Lesson summary

Azure StorageV2 is the foundation for Brewbase's object storage needs. Standard LRS suits dev; ZRS suits production. Access tiers (Hot → Cool → Archive) control cost; lifecycle policies automate tier transitions. Enable versioning and soft-delete before the first write. Use managed identity for app access and user delegation SAS for time-limited sharing. Brewbase storage now has private access only, versioning, and an automated tiering policy.

## 14. Further learning

- [Azure Blob Storage documentation](https://learn.microsoft.com/en-us/azure/storage/blobs/)
- [Azure Storage redundancy](https://learn.microsoft.com/en-us/azure/storage/common/storage-redundancy)
- [SAS tokens overview](https://learn.microsoft.com/en-us/azure/storage/common/storage-sas-overview)
- [Lifecycle management policies](https://learn.microsoft.com/en-us/azure/storage/blobs/lifecycle-management-overview)
