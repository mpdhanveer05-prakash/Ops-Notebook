---
id: C18-L18
title: "Container Registry and Container Apps"
course: C18
module: C18-M4
lesson_number: 18
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 135
---

## 1. Lesson introduction

Brewbase's orders-api and worker run as containers. Azure Container Registry (ACR) stores and builds images; Azure Container Apps (ACA) runs them without cluster management. Together they provide a path from `docker build` to a scalable, production-grade container environment. This lesson builds the orders-api image with ACR Tasks, deploys it to Container Apps with a managed identity pulling from the registry, and walks through revisions, ingress, and scale-to-zero.

## 2. Prerequisites

- Completed L16 (managed identity pattern), C12 (Docker fundamentals — building images)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create an Azure Container Registry and push an image using ACR Tasks
2. Deploy an application to Azure Container Apps with ingress, secrets, and a scale rule
3. Manage traffic splitting between two revisions
4. Choose between App Service, Container Apps, Container Instances, and AKS
5. Configure scale-to-zero and understand its implications

## 4. Conceptual explanation

### Azure Container Registry

| Feature | Basic | Standard | Premium |
|---|---|---|---|
| Storage | 10 GB | 100 GB | 500 GB |
| Image throughput | Lower | Higher | Higher + geo-replication |
| Geo-replication | No | No | Yes |
| Private link | Yes | Yes | Yes |
| Retention policies | No | No | Yes |

Disable the admin user; use `AcrPull` and `AcrPush` roles for identity-based access.

**ACR Tasks** build images in the cloud without a local Docker daemon:
```
az acr build --registry <name> --image orders-api:v1 .
```

### Azure Container Apps concepts

| Concept | Description |
|---|---|
| **Environment** | Shared boundary (VNet, Log Analytics workspace) for a set of apps |
| **App** | A single containerised application |
| **Revision** | An immutable snapshot of an app's configuration |
| **Ingress** | HTTP/HTTPS routing; can be internal (VNet only) or external |
| **Scale rule** | KEDA-based rule that adds/removes replicas (HTTP requests, queue depth, CPU, cron) |

### Platform choice matrix

| Need | Service |
|---|---|
| .NET or Node.js PaaS with slots | App Service |
| Containerised microservice, scale-to-zero | Container Apps |
| Short-lived batch task | Container Apps Job or Container Instances |
| Kubernetes with full control | AKS |

See also diagram [C18-D10](../diagrams/C18-D10_Choosing_an_Azure_compute_platform_for_each_Brewbase_component.md).

## 5. Architecture and working principles

```mermaid
%% C18-D10 — Choosing an Azure compute platform for each Brewbase component
graph TD
    ACR[Azure Container Registry\norders-api:v1 and v2] -->|AcrPull via MI| ACA[Container Apps\norders-api]
    ACA -->|20% traffic| Rev2[Revision v2\nnew code]
    ACA -->|80% traffic| Rev1[Revision v1\ncurrent code]
    ACA -->|scale rule HTTP| Scale[0 to N replicas]
    ACA -->|VNet integration| PG[PostgreSQL\ndata-subnet]
    ACA -->|managed identity| KV[Key Vault secret]
    WorkerJob[Container Apps Job\nBrewbase worker] --> Queue[Storage Queue]
```

## 6. Real-world engineering examples

**Canary deployment with traffic splitting:** A team deployed a new version of their payments microservice to a Container Apps revision, split traffic 90/10 between old and new, watched error rates in Application Insights for 10 minutes, then shifted to 100 % new. Total risk window: 10 minutes of 10 % traffic.

**Scale-to-zero in production:** A B2B SaaS company ran 40 Container Apps for different customer tenants. With scale-to-zero, apps serving no traffic consume no compute. 90 % of their Container Apps billed zero compute outside business hours, reducing the monthly bill by 60 %.

**Brewbase context:** The orders-api runs on Container Apps with external ingress (port 443). The Brewbase worker runs as a Container Apps Job triggered by queue depth. The worker scales to zero between order bursts.

## 7. Technical demonstration

```bash
RG="brewbase-dev-app-rg"
LOC="eastus"

# 1. Create Azure Container Registry
ACR_NAME="brewbasedevacr$(openssl rand -hex 3)"
az acr create \
  --name $ACR_NAME --resource-group $RG \
  --sku Basic --admin-enabled false \
  --location $LOC \
  --tags env=dev team=platform project=brewbase

# 2. Build and push the orders-api image with ACR Tasks (no local Docker required)
# From the orders-api source directory:
az acr build \
  --registry $ACR_NAME \
  --image orders-api:v1 \
  --file Dockerfile \
  .

# 3. Create a Container Apps environment (shared Log Analytics workspace)
WORKSPACE_ID=$(az monitor log-analytics workspace list \
  --resource-group $RG --query '[0].customerId' -o tsv)
WORKSPACE_KEY=$(az monitor log-analytics workspace get-shared-keys \
  --resource-group $RG --workspace-name $(az monitor log-analytics workspace list \
  --resource-group $RG --query '[0].name' -o tsv) --query primarySharedKey -o tsv)

az containerapp env create \
  --name brewbase-dev-aca-env \
  --resource-group $RG \
  --location $LOC \
  --logs-destination log-analytics \
  --logs-workspace-id $WORKSPACE_ID \
  --logs-workspace-key $WORKSPACE_KEY \
  --tags env=dev project=brewbase

# 4. Create user-assigned MI and grant AcrPull
MI_RESOURCE_ID=$(az identity show --name brewbase-dev-orders-mi \
  --resource-group brewbase-dev-shared-rg --query id -o tsv)
MI_CLIENT_ID=$(az identity show --name brewbase-dev-orders-mi \
  --resource-group brewbase-dev-shared-rg --query clientId -o tsv)
MI_PRINCIPAL=$(az identity show --name brewbase-dev-orders-mi \
  --resource-group brewbase-dev-shared-rg --query principalId -o tsv)
ACR_ID=$(az acr show --name $ACR_NAME --resource-group $RG --query id -o tsv)
az role assignment create --assignee $MI_PRINCIPAL --role AcrPull --scope $ACR_ID

# 5. Deploy the orders-api to Container Apps
KV_NAME=$(az keyvault list --resource-group brewbase-dev-data-rg --query '[0].name' -o tsv)
az containerapp create \
  --name brewbase-orders-api \
  --resource-group $RG \
  --environment brewbase-dev-aca-env \
  --image "$ACR_NAME.azurecr.io/orders-api:v1" \
  --registry-server "$ACR_NAME.azurecr.io" \
  --registry-identity $MI_RESOURCE_ID \
  --user-assigned $MI_RESOURCE_ID \
  --target-port 8080 \
  --ingress external \
  --min-replicas 0 --max-replicas 5 \
  --env-vars DB_PASSWORD=secretref:db-password \
  --secrets "db-password=keyvaultref:https://$KV_NAME.vault.azure.net/secrets/db-password,identityref:$MI_RESOURCE_ID" \
  --scale-rule-name http-scale --scale-rule-type http \
  --scale-rule-http-concurrency 10 \
  --tags env=dev project=brewbase

# 6. Deploy revision v2 with 20% traffic split
az acr build --registry $ACR_NAME --image orders-api:v2 --file Dockerfile .
az containerapp update \
  --name brewbase-orders-api --resource-group $RG \
  --image "$ACR_NAME.azurecr.io/orders-api:v2" \
  --revision-suffix v2

# Split traffic 80/20
az containerapp ingress traffic set \
  --name brewbase-orders-api --resource-group $RG \
  --revision-weight "brewbase-orders-api--v1=80" "brewbase-orders-api--v2=20"

# 7. Scale to zero (wait a few minutes; replicas go to 0)
az containerapp show \
  --name brewbase-orders-api --resource-group $RG \
  --query "properties.template.scale.minReplicas"
```

## 8. Hands-on lab

See [labs/LAB18_orders-api_on_Container_Apps_from_a_private_registry/README.md](../labs/LAB18_orders-api_on_Container_Apps_from_a_private_registry/README.md).

**Goal:** Build the orders-api image with ACR Tasks, deploy to Container Apps with managed identity, AcrPull, and a Key Vault secret; deploy a second revision with 20 % traffic; scale to zero.

**Success criteria:**
- Both revisions serve traffic in the 80/20 split
- `az containerapp revision list --name brewbase-orders-api` shows two active revisions
- Replicas go to 0 after idle period: `az containerapp show --query "properties.runningStatus"`

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| ACR admin user enabled | Credentials in plain text | Disable admin user; use AcrPull role on the managed identity |
| AcrPull not assigned to kubelet identity | `ImagePullBackOff` | Assign AcrPull to the managed identity used for image pulls |
| Container port not set | App returns 502 from Container Apps | Set `--target-port` to match what the container listens on |
| Ingress set to internal but client is external | Requests time out | Use `--ingress external` for internet-facing apps |
| Scale rule not set; min-replicas 0 | App never scales out | Set `--scale-rule-type http` or other KEDA-based rule |

## 10. Best practices

1. **Disable ACR admin user** — the admin username and password are credentials that can be leaked; use managed identity with AcrPull role instead.
2. **Tag images with git commit SHA, not `latest`** — `latest` is mutable; a rollback cannot reliably return to a known state without an immutable tag.
3. **Use Key Vault references for Container Apps secrets** — `secretref:` with a Key Vault URI is preferred over storing secret values in Container Apps secrets.
4. **Set min-replicas to 0 for cost savings** — Container Apps with min-replicas 0 billed zero when idle; set min-replicas 1 only for apps with strict latency requirements.
5. **Use ACR Tasks for CI builds** — cloud builds avoid dependency on a local Docker daemon and integrate with ACR's vulnerability scanning.

## 11. Knowledge check

1. ACR Tasks allow you to:
   a) Deploy containers to Kubernetes  b) Build container images in the Azure cloud without a local Docker daemon  c) Scan images for vulnerabilities automatically  d) Pull images to a VM

2. A Container Apps revision is:
   a) A new deployment that replaces the existing one  b) An immutable snapshot of the app's configuration  c) A separate environment for staging  d) A deployment slot equivalent

3. The `AcrPull` role is required on:
   a) The Container Apps environment  b) The Log Analytics workspace  c) The managed identity that the Container Apps app uses to pull images  d) The Container Registry resource group

4. Container Apps scale-to-zero means:
   a) The app is deleted when idle  b) The number of replicas reduces to zero when there is no traffic, billing zero compute  c) The app pauses and resumes on the next request with no cold start  d) Autoscale is disabled

**Answers:** 1-b, 2-b, 3-c, 4-b

## 12. Practical assignment

1. Create an ACR geo-replication to `eastus2` (Premium SKU required) and observe that the image is available in both regions.
2. Configure a Container Apps Job for the Brewbase worker that runs when the Storage queue depth exceeds 10 messages.
3. Set a cron scale rule that pre-warms the orders-api to 2 replicas every weekday at 08:00 UTC and scales back to 0 at 20:00 UTC.

## 13. Lesson summary

Azure Container Registry stores images securely with no admin credentials; ACR Tasks build in the cloud. Container Apps runs containerised workloads with scale-to-zero, ingress, secrets, and traffic splitting between revisions — all without cluster management. The platform choice matrix helps decide when to use App Service, Container Apps, Container Instances, or AKS. Brewbase's orders-api is now deployed to Container Apps with a managed identity pulling from ACR, a Key Vault reference for the database password, and an HTTP scale rule.

## 14. Further learning

- [Azure Container Registry documentation](https://learn.microsoft.com/en-us/azure/container-registry/)
- [Azure Container Apps documentation](https://learn.microsoft.com/en-us/azure/container-apps/)
- [Container Apps scale rules](https://learn.microsoft.com/en-us/azure/container-apps/scale-app)
- [Choose the right container option](https://learn.microsoft.com/en-us/azure/container-apps/compare-options)
