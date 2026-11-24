---
id: C18-L13
title: "Key Vault and managed identities"
course: C18
module: C18-M3
lesson_number: 13
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 105
---

## 1. Lesson introduction

Brewbase's PostgreSQL password, Stripe API key, and SMTP credentials must never appear in source code, container images, or environment variables. Azure Key Vault stores secrets, keys, and certificates. Managed identities let container apps, functions, and VMs fetch those secrets at runtime without any stored credential. This lesson sets up the Brewbase Key Vault, stores the database password, and shows how the orders-api reads it at startup.

## 2. Prerequisites

- Completed L02 (managed identities created), L08 (private DNS zone for `privatelink.vaultcore.azure.net`)
- Contributor on `data-rg`

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create an Azure Key Vault and configure RBAC access control
2. Store a secret and retrieve it with the CLI
3. Grant a managed identity access to Key Vault secrets using RBAC
4. Retrieve a secret at runtime using the Azure SDK or the REST API
5. Enable soft-delete, purge protection, and audit logging on Key Vault

## 4. Conceptual explanation

### Key Vault access models

Key Vault supports two access models:
- **Vault access policy** (legacy) — coarse-grained; sets GET/LIST/SET on the whole vault
- **RBAC** (recommended) — fine-grained; uses roles like `Key Vault Secrets User` on individual secrets

Brewbase uses RBAC. The orders-api MI gets `Key Vault Secrets User` on the specific secret, not the whole vault.

### Key Vault roles

| Role | Allowed operations |
|---|---|
| `Key Vault Administrator` | Full control including delete |
| `Key Vault Secrets Officer` | Create, read, update, delete secrets |
| `Key Vault Secrets User` | Read secrets only (get, list) |
| `Key Vault Reader` | Read metadata only |

### Key Vault object types

| Type | Purpose |
|---|---|
| **Secret** | Passwords, API keys, connection strings |
| **Key** | Encryption keys (RSA, EC); can be used for Transparent Data Encryption |
| **Certificate** | X.509 certificates with auto-renewal via DigiCert or Let's Encrypt |

### Soft-delete and purge protection

- **Soft-delete** (now mandatory) — deleted objects go to a "deleted" state for 90 days; recoverable
- **Purge protection** — prevents permanent deletion during the retention period; required for compliance

## 5. Architecture and working principles

```mermaid
graph TD
    OrdersApp[orders-api\nContainer App] --> KVRBAC[Key Vault RBAC:\nKey Vault Secrets User]
    KVRBAC --> KV[Key Vault: brewbase-dev-kv]
    KV --> Secret[Secret: db-password]
    KV --> Secret2[Secret: stripe-api-key]
    KV --> PE[Private endpoint\ndata-subnet]
    PE --> OrdersApp
    Admin[brewbase-admins group] --> KVOfficer[Key Vault Secrets Officer]
    KVOfficer --> KV
```

## 6. Real-world engineering examples

**Secret in environment variable:** A developer hard-coded a database password in a Docker Compose file, committed it to GitHub, and GitHub's secret scanning alerted within 30 seconds. The credential was rotated, and Key Vault integration was added. The fix took 4 hours; the initial leak took 4 seconds.

**Access policy sprawl:** A company with 50 Key Vaults used vault access policies. When an engineer left, their ID had to be manually removed from all 50 vaults. RBAC at the vault or secret level, combined with group membership, means removing the person from the Entra group revokes all Key Vault access instantly.

**Brewbase context:** Every secret Brewbase needs lives in Key Vault. No secret appears in app config, Kubernetes secrets (unless synced from Key Vault), or CI pipeline variables.

## 7. Technical demonstration

```bash
RG="brewbase-dev-data-rg"
LOC="eastus"
SUB_ID=$(az account show --query id -o tsv)

# 1. Create Key Vault with RBAC authorization
KV_NAME="brewbase-dev-kv-$(openssl rand -hex 3)"
az keyvault create \
  --name $KV_NAME \
  --resource-group $RG \
  --location $LOC \
  --enable-rbac-authorization true \
  --soft-delete-retention-days 90 \
  --enable-purge-protection true \
  --tags env=dev team=data project=brewbase

# 2. Grant yourself Secrets Officer
MY_ID=$(az ad signed-in-user show --query id -o tsv)
az role assignment create \
  --assignee $MY_ID \
  --role "Key Vault Secrets Officer" \
  --scope "/subscriptions/$SUB_ID/resourceGroups/$RG/providers/Microsoft.KeyVault/vaults/$KV_NAME"

# 3. Store the database password
az keyvault secret set \
  --vault-name $KV_NAME \
  --name "db-password" \
  --value "$(openssl rand -base64 24)" \
  --description "PostgreSQL admin password for Brewbase dev"

az keyvault secret set \
  --vault-name $KV_NAME \
  --name "stripe-api-key" \
  --value "sk_test_placeholder"

# 4. Grant orders-api managed identity read access
ORDERS_MI_PRINCIPAL=$(az identity show \
  --name brewbase-dev-worker-mi \
  --resource-group brewbase-dev-shared-rg \
  --query principalId -o tsv)
az role assignment create \
  --assignee $ORDERS_MI_PRINCIPAL \
  --role "Key Vault Secrets User" \
  --scope "/subscriptions/$SUB_ID/resourceGroups/$RG/providers/Microsoft.KeyVault/vaults/$KV_NAME/secrets/db-password"

# 5. Create private endpoint (using the DNS zone from L08 prerequisite)
KV_ID=$(az keyvault show --name $KV_NAME --resource-group $RG --query id -o tsv)
az network private-endpoint create \
  --name brewbase-kv-pe \
  --resource-group brewbase-dev-network-rg \
  --vnet-name brewbase-dev-vnet \
  --subnet data-subnet \
  --private-connection-resource-id $KV_ID \
  --group-id vault \
  --connection-name "brewbase-kv-connection" --location $LOC

# 6. Enable diagnostic logs (Key Vault audit)
DIAG_SA=$(az storage account list --resource-group $RG --query "[0].id" -o tsv)
az monitor diagnostic-settings create \
  --name kv-audit \
  --resource $KV_ID \
  --storage-account $DIAG_SA \
  --logs '[{"category":"AuditEvent","enabled":true}]'
```

## 8. Hands-on lab

See [labs/LAB13_The_Brewbase_database_password_lives_in_Key_Vault/README.md](../labs/LAB13_The_Brewbase_database_password_lives_in_Key_Vault/README.md).

**Goal:** Create the Key Vault with RBAC, store the DB password and Stripe key, grant the worker MI read access, and verify the app can retrieve the secret.

**Success criteria:**
- `az keyvault secret show --name db-password --vault-name <kv>` returns the secret (as Secrets Officer)
- Worker MI can read `db-password` but cannot list all secrets
- Diagnostic logs show the GET operation in the storage account

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Vault access policy instead of RBAC | Cannot use fine-grained secret-level RBAC | Set `--enable-rbac-authorization true` on creation; cannot change after |
| Forgetting to grant own account access | "ForbiddenByPolicy" when trying to add secrets | Add `Key Vault Secrets Officer` to your own account |
| Private endpoint not linked to DNS zone | App resolves Key Vault to public IP | Create DNS zone group for the Key Vault private endpoint |
| Secret name with unsupported characters | "BadRequest: Invalid secret name" | Names can only contain alphanumeric chars and hyphens |
| Purge protection prevents deletion during learning | Cannot delete the vault for cleanup | Use a vault without purge protection for dev/learning environments |

## 10. Best practices

1. **RBAC over vault access policies** — RBAC supports secret-level permissions and uses standard Azure role management.
2. **Purge protection in production** — prevents accidental permanent deletion; acceptable trade-off for compliance.
3. **One Key Vault per application environment** — dev, staging, prod each have their own vault; a misconfiguration cannot cross environments.
4. **Audit log every GET** — enable diagnostic settings to a Log Analytics workspace; alert on unusual access patterns.
5. **Secret rotation** — set an expiry date on each secret and use Key Vault's near-expiry alerts (`ExpiryTime` event in Event Grid) to trigger rotation runbooks.

## 11. Knowledge check

1. The correct Key Vault role for an application that only needs to read a secret is:
   a) Key Vault Administrator  b) Key Vault Secrets Officer  c) Key Vault Secrets User  d) Key Vault Reader

2. Purge protection in Key Vault:
   a) Prevents any deletion  b) Prevents permanent deletion during the soft-delete retention period  c) Only applies to keys, not secrets  d) Requires RBAC authorization model

3. A managed identity retrieving a Key Vault secret means:
   a) The secret is stored in the app's config file  b) No credential is stored; Azure manages the token exchange  c) A client secret is generated for the MI  d) The secret is copied to an environment variable at startup

4. Key Vault secret names may contain:
   a) Alphanumeric characters and hyphens only  b) Any printable ASCII character  c) Spaces and underscores  d) Forward slashes for hierarchy

**Answers:** 1-c, 2-b, 3-b, 4-a

## 12. Practical assignment

1. Set an expiry date of 90 days from today on the `db-password` secret and enable an Event Grid subscription for the `Microsoft.KeyVault.SecretNearExpiry` event.
2. Create a new secret version for `stripe-api-key` with the value `sk_test_v2_placeholder`, then verify only the latest version is returned by default.
3. Use `az monitor activity-log list` to find the last 5 Key Vault operations performed in the last hour.

## 13. Lesson summary

Azure Key Vault stores secrets, keys, and certificates. Use the RBAC access model with `Key Vault Secrets User` for read-only app access — never vault access policies for new vaults. Managed identities retrieve secrets at runtime with no stored credentials. Enable soft-delete, purge protection, and audit logging. Brewbase's database password and Stripe key now live in Key Vault; the worker managed identity can read them without any credential in the app configuration.

## 14. Further learning

- [Azure Key Vault documentation](https://learn.microsoft.com/en-us/azure/key-vault/)
- [Key Vault RBAC guide](https://learn.microsoft.com/en-us/azure/key-vault/general/rbac-guide)
- [Managed identities with Key Vault](https://learn.microsoft.com/en-us/azure/key-vault/general/tutorial-net-create-vault-azure-web-app)
- [Key Vault secrets rotation](https://learn.microsoft.com/en-us/azure/key-vault/secrets/tutorial-rotation)
