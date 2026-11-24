---
id: C18-L16
title: "App Service for the Brewbase inventory API"
course: C18
module: C18-M4
lesson_number: 16
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 135
---

## 1. Lesson introduction

Brewbase's .NET inventory-api needs a managed PaaS host that handles runtime patching, TLS termination, auto-scaling, and deployment slots. Azure App Service is Microsoft's answer. This lesson deploys the inventory-api to an App Service plan, wires it to Key Vault for secrets, enables VNet integration so it can reach PostgreSQL privately, and covers the operational tools: log stream, Kudu, health checks, and deployment slots.

## 2. Prerequisites

- Completed L13 (Key Vault with RBAC) and L06 (VNet with app-subnet)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Choose an App Service plan tier for a stated requirement
2. Deploy the .NET inventory-api with app settings and a Key Vault reference
3. Configure VNet integration for outbound private connectivity
4. Enable health checks and read application logs
5. Use deployment slots to perform a zero-downtime swap

## 4. Conceptual explanation

### App Service plan tiers

| Tier | Auto-scale | Deployment slots | VNet integration | Custom domain | Cost |
|---|---|---|---|---|---|
| **Free (F1)** | No | No | No | No | Free |
| **Basic (B1)** | No | No | No | Yes | ~$13/mo |
| **Standard (S1)** | Yes (manual) | 5 | Yes | Yes | ~$73/mo |
| **Premium v3 (P1v3)** | Yes (auto) | 20 | Yes (enhanced) | Yes | ~$133/mo |
| **Isolated (I1v2)** | Yes | 20 | Dedicated (ASE) | Yes | ~$300+/mo |

A plan is the compute unit; multiple apps share one plan. An app is a deployment unit; it has its own settings and identity.

### Key Vault references

App Service supports Key Vault references in app settings:
```
DATABASE_URL = @Microsoft.KeyVault(SecretUri=https://brewbase-dev-kv.vault.azure.net/secrets/db-password/)
```

The reference resolves at runtime; the app sees the secret value. The app's managed identity needs `Key Vault Secrets User` on the vault.

### VNet integration

App Service apps connect to resources in a VNet via **VNet integration** (outbound only). The app gets a private IP from a dedicated `/28` subnet called the integration subnet. With `--vnet-route-all-enabled true`, all outbound traffic (including DNS) goes through the VNet.

For inbound private connectivity (no public endpoint), use a **private endpoint** on the App Service app.

### Deployment slots

A slot is a live copy of the app with its own settings and URL. The `staging` slot can be:
- Deployed to and tested without touching production
- Swapped with production in a zero-downtime blue/green operation
- Rolled back by swapping again

Slots require Standard tier or above.

## 5. Architecture and working principles

```mermaid
%% C18-D09 — App Service plan, app, slot, and identity
graph TD
    Internet[Internet] --> APGW[Application Gateway\nweb-subnet]
    APGW --> App[inventory-api\nApp Service Plan S1]
    App -->|VNet integration\napp-subnet| PG[PostgreSQL\ndata-subnet via private endpoint]
    App -->|Key Vault reference\ndata-subnet| KV[Key Vault\ndata-subnet via private endpoint]
    App --> Staging[Staging slot\nsame plan]
    App --> Logs[Log stream\nApplication Insights]
```

See also diagram [C18-D09](../diagrams/C18-D09_App_Service_plan_app_slot_and_identity.md).

## 6. Real-world engineering examples

**Deployment slot swap:** A financial services company deployed a new version of their API to a staging slot, ran smoke tests, and swapped it with production in under 30 seconds with zero dropped connections. When the new version had a subtle bug, they swapped back in 15 seconds.

**Key Vault reference failure:** A team added a Key Vault reference but the app failed to start. The managed identity had `Key Vault Reader` (metadata only) instead of `Key Vault Secrets User` (read secrets). The portal showed the app setting's reference status as "Failed" with a clear error.

**Brewbase context:** The inventory-api runs on App Service Standard S1 for slot support. Dev uses F1 (no VNet integration, no slots). The staging slot gets 10 % of traffic during canary deployments.

## 7. Technical demonstration

```bash
RG="brewbase-dev-app-rg"
LOC="eastus"

# 1. Create App Service plan (Standard for VNet integration + slots)
az appservice plan create \
  --name brewbase-dev-app-plan \
  --resource-group $RG \
  --location $LOC \
  --sku S1 \
  --is-linux \
  --tags env=dev team=platform project=brewbase

# 2. Create the web app (inventory-api, .NET 8)
az webapp create \
  --name brewbase-dev-inventory-api \
  --resource-group $RG \
  --plan brewbase-dev-app-plan \
  --runtime "DOTNETCORE:8.0" \
  --tags env=dev team=platform project=brewbase

# 3. Create user-assigned managed identity
az identity create \
  --name brewbase-dev-inventory-mi \
  --resource-group brewbase-dev-shared-rg \
  --location $LOC

MI_CLIENT_ID=$(az identity show --name brewbase-dev-inventory-mi \
  --resource-group brewbase-dev-shared-rg --query clientId -o tsv)
MI_RESOURCE_ID=$(az identity show --name brewbase-dev-inventory-mi \
  --resource-group brewbase-dev-shared-rg --query id -o tsv)

# 4. Assign managed identity to the app
az webapp identity assign \
  --name brewbase-dev-inventory-api \
  --resource-group $RG \
  --identities $MI_RESOURCE_ID

# 5. Configure app settings with Key Vault reference
KV_NAME=$(az keyvault list --resource-group brewbase-dev-data-rg --query "[0].name" -o tsv)
az webapp config appsettings set \
  --name brewbase-dev-inventory-api \
  --resource-group $RG \
  --settings \
    DB_PASSWORD="@Microsoft.KeyVault(SecretUri=https://$KV_NAME.vault.azure.net/secrets/db-password/)" \
    ASPNETCORE_ENVIRONMENT=Development

# 6. Configure VNet integration (requires dedicated subnet /28)
az webapp vnet-integration add \
  --name brewbase-dev-inventory-api \
  --resource-group $RG \
  --vnet brewbase-dev-vnet \
  --subnet app-subnet

az webapp config set \
  --name brewbase-dev-inventory-api \
  --resource-group $RG \
  --vnet-route-all-enabled true

# 7. Configure health check
az webapp config set \
  --name brewbase-dev-inventory-api \
  --resource-group $RG \
  --health-check-path /readyz

# 8. Enable logging and stream logs
az webapp log config \
  --name brewbase-dev-inventory-api \
  --resource-group $RG \
  --application-logging filesystem \
  --level information
az webapp log tail \
  --name brewbase-dev-inventory-api \
  --resource-group $RG

# 9. Create staging slot (requires Standard or above)
az webapp deployment slot create \
  --name brewbase-dev-inventory-api \
  --resource-group $RG \
  --slot staging

# Deploy to staging then swap:
# az webapp deploy --name brewbase-dev-inventory-api --resource-group $RG --slot staging --src-path ./publish.zip
# az webapp deployment slot swap --name brewbase-dev-inventory-api --resource-group $RG --slot staging
```

## 8. Hands-on lab

See [labs/LAB16_Inventory_API_on_App_Service_with_secrets_from_Key_Vault/README.md](../labs/LAB16_Inventory_API_on_App_Service_with_secrets_from_Key_Vault/README.md).

**Goal:** Deploy the inventory-api to an App Service plan with a managed identity, Key Vault reference, health check, and VNet integration. Optional: scale to Standard, deploy to a staging slot, and swap.

**Success criteria:**
- `/readyz` returns HTTP 200: `curl https://brewbase-dev-inventory-api.azurewebsites.net/readyz`
- Key Vault reference status shows "Resolved" in the app settings blade
- VNet integration subnet appears: `az webapp vnet-integration list`

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Wrong managed identity role for Key Vault | App setting shows "Failed (Forbidden)" | Assign `Key Vault Secrets User` on the vault (not Contributor) |
| VNet integration subnet not delegated | Integration fails | Delegate the integration subnet to `Microsoft.Web/serverFarms` |
| VNet route all not enabled | App cannot reach private endpoints | Set `--vnet-route-all-enabled true` |
| Free plan used for VNet integration | Integration option greyed out | Upgrade to Standard or Premium |
| Always On not enabled on Basic tier | App cold-starts (stops after 20 min idle) | Enable Always On in configuration |

## 10. Best practices

1. **Use VNet integration with `--vnet-route-all-enabled true`** — without this, DNS queries go to Azure public resolvers and bypass private DNS zones.
2. **Use Key Vault references, not plain app settings** — secrets in app settings are visible to everyone with Reader access on the resource; Key Vault references are not.
3. **Use deployment slots for all production deployments** — swap after smoke tests; roll back in seconds with another swap.
4. **Enable health check on /readyz** — App Service removes unhealthy instances from the load balancer pool without manual intervention.
5. **Use separate managed identities per app** — one MI per app limits blast radius if an identity is compromised.

## 11. Knowledge check

1. VNet integration on App Service provides:
   a) Inbound private connectivity from the VNet to the app  b) Outbound connectivity from the app to resources in the VNet  c) Both inbound and outbound private connectivity  d) DNS resolution only

2. A Key Vault reference in an App Service app setting requires:
   a) The app to have `Key Vault Administrator` role  b) The app's managed identity to have `Key Vault Secrets User` on the vault  c) The vault to have public network access enabled  d) The vault to use vault access policies

3. App Service deployment slots are available from which tier?
   a) Free  b) Basic  c) Standard  d) Premium v3 only

4. The `--vnet-route-all-enabled true` flag forces:
   a) All inbound traffic through the VNet  b) All outbound traffic including DNS through the VNet  c) Only database traffic through the VNet  d) Traffic to private endpoints only

**Answers:** 1-b, 2-b, 3-c, 4-b

## 12. Practical assignment

1. Enable Application Insights on the inventory-api and trigger 10 HTTP requests; then find the requests in Application Insights live metrics.
2. Set a custom health check that returns 503 when a required environment variable is missing, and observe App Service marking the instance unhealthy.
3. Configure autoscale on the Standard S1 plan to add instances when average CPU exceeds 70 % for 5 minutes.

## 13. Lesson summary

App Service plans are the billing unit; apps are the deployment unit. Standard S1 is the minimum tier for VNet integration and deployment slots. Key Vault references resolve at runtime through the app's managed identity — no secrets in app settings. VNet integration with `vnet-route-all-enabled` sends all outbound traffic through the VNet, including private DNS. Deployment slots allow zero-downtime blue/green deployments. The inventory-api is now deployed, connected to PostgreSQL through a private endpoint, and reads its database password from Key Vault.

## 14. Further learning

- [Azure App Service documentation](https://learn.microsoft.com/en-us/azure/app-service/)
- [App Service VNet integration](https://learn.microsoft.com/en-us/azure/app-service/overview-vnet-integration)
- [Key Vault references in App Service](https://learn.microsoft.com/en-us/azure/app-service/app-service-key-vault-references)
- [Deployment slots](https://learn.microsoft.com/en-us/azure/app-service/deploy-staging-slots)
