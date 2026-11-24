---
id: C18-L19
title: "Provisioning AKS for Brewbase"
course: C18
module: C18-M4
lesson_number: 19
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

Teams that need full Kubernetes control — custom admission controllers, complex scheduling, Istio, or compliance requirements — graduate from Container Apps to AKS. Provisioning AKS correctly takes more steps than other Azure services: the cluster needs Entra ID integration, Azure RBAC for Kubernetes authorisation, a network plugin, ACR access, and workload identity for pods to access Azure resources. This lesson provisions a production-ready AKS cluster for Brewbase and validates it against a readiness checklist.

## 2. Prerequisites

- Completed L18 (ACR with the orders-api image), C15 (Kubernetes fundamentals and the Brewbase Helm chart)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare AKS tiers and explain when each is appropriate
2. Provision an AKS cluster with Entra ID integration, Azure RBAC, and Azure CNI Overlay
3. Grant a group Kubernetes namespace access with Azure RBAC
4. Configure workload identity so pods can access Azure resources without secrets
5. Plan node pool upgrades and maintenance windows

## 4. Conceptual explanation

### AKS tiers

| Tier | Control plane SLA | Features | Cost |
|---|---|---|---|
| **Free** | No SLA | Basic cluster | No control-plane charge |
| **Standard** | 99.9 % SLA | Defender, Uptime SLA | ~$0.10/hr per cluster |
| **Premium** | 99.95 % SLA | LTS Kubernetes support (2 yr) | ~$0.60/hr per cluster |

For Brewbase production: Standard tier. For learning and dev: Free tier.

### AKS Automatic vs Standard

| | AKS Automatic | AKS Standard |
|---|---|---|
| Node auto-provisioning | Yes (Karpenter-based) | Optional |
| Network plugin | Azure CNI Overlay (fixed) | Configurable |
| Upgrade management | Automatic | Configured manually or via channel |
| Customisation | Less | Full |

AKS Automatic is Microsoft's managed opinionated cluster. Use Standard for Brewbase (need control over networking and upgrade timing).

### Azure RBAC for Kubernetes

Role assignments on the AKS cluster or namespace map Entra ID users and groups to Kubernetes RBAC. No need for `ClusterRoleBindings` from YAML; Azure RBAC roles include:
- `Azure Kubernetes Service RBAC Cluster Admin` — full cluster access
- `Azure Kubernetes Service RBAC Admin` — namespace admin
- `Azure Kubernetes Service RBAC Reader` — read-only
- `Azure Kubernetes Service RBAC Writer` — deploy workloads

### Workload Identity

Pods access Azure resources (Key Vault, Storage, Service Bus) without secrets through Workload Identity:
1. Create a user-assigned managed identity
2. Create a Kubernetes service account annotated with the MI client ID
3. Create a federated credential linking the OIDC issuer, namespace, and service account name
4. The pod uses the service account; the token is exchanged for an Azure AD token

See also diagram [C18-D11](../diagrams/C18-D11_AKS_with_Entra_ID_RBAC_and_workload_identity.md).

## 5. Architecture and working principles

```mermaid
%% C18-D11 — AKS with Entra ID RBAC and workload identity
graph TD
    EntraGroup[brewbase-devs group\nEntra ID] -->|AKS RBAC Reader| BrewbaseNS[brewbase namespace\nAKS cluster]
    WorkerPod[worker pod\nservice account: worker-sa] --> OIDC[AKS OIDC issuer]
    OIDC --> EntraID[Entra ID\nworkload identity federation]
    EntraID --> MI[User-assigned MI\nbrewhbase-dev-worker-mi]
    MI -->|Storage Blob Data Reader| Storage[Azure Storage]
    AKS[AKS Free tier\nAzure CNI Overlay] -->|kubelet identity AcrPull| ACR[Azure Container Registry]
    SystemPool[System node pool\nStandard_D2s_v3 x2] --> AKS
    UserPool[User node pool\nStandard_D4s_v3 x2] --> AKS
```

## 6. Real-world engineering examples

**Missing AcrPull on kubelet identity:** A team provisioned a new AKS cluster and deployed their app. All pods went into `ImagePullBackOff`. The kubelet identity needs `AcrPull` on the ACR resource; it is not automatically inherited from the subscription. The fix: `az aks update --attach-acr` or a manual role assignment.

**Local accounts left enabled:** A financial institution's AKS cluster had local accounts (`--disable-local-accounts` not set). A developer used `az aks get-credentials --admin` to get cluster-admin credentials and deployed to production directly, bypassing the RBAC review process. Local accounts should be disabled in production.

**Brewbase context:** Brewbase on AKS uses the Free tier cluster with two node pools, local accounts disabled, Azure RBAC enabled, and workload identity for the worker pod to read blobs without a service account token or secret.

## 7. Technical demonstration

```bash
RG="brewbase-dev-app-rg"
LOC="eastus"
ACR_NAME=$(az acr list --resource-group $RG --query "[0].name" -o tsv)
CLUSTER_NAME="brewbase-dev-aks"

# 1. Create AKS cluster (Free tier, Entra ID integration, Azure RBAC, Azure CNI Overlay)
az aks create \
  --name $CLUSTER_NAME \
  --resource-group $RG \
  --location $LOC \
  --tier free \
  --kubernetes-version 1.31 \
  --node-count 2 \
  --node-vm-size Standard_D2s_v3 \
  --network-plugin azure \
  --network-plugin-mode overlay \
  --enable-aad \
  --enable-azure-rbac \
  --disable-local-accounts \
  --enable-oidc-issuer \
  --enable-workload-identity \
  --attach-acr $ACR_NAME \
  --tags env=dev team=platform project=brewbase

# 2. Get credentials (uses Entra ID auth)
az aks get-credentials \
  --name $CLUSTER_NAME \
  --resource-group $RG

# 3. Grant the brewbase-devs group Kubernetes RBAC Reader on the brewbase namespace
BREWBASE_GROUP_ID=$(az ad group show --group "brewbase-devs" --query id -o tsv)
AKS_ID=$(az aks show --name $CLUSTER_NAME --resource-group $RG --query id -o tsv)
az role assignment create \
  --assignee $BREWBASE_GROUP_ID \
  --role "Azure Kubernetes Service RBAC Reader" \
  --scope "$AKS_ID/namespaces/brewbase"

# 4. Create a user-assigned managed identity for the worker workload identity
MI_NAME="brewbase-dev-worker-wi"
az identity create --name $MI_NAME --resource-group $RG --location $LOC
MI_CLIENT_ID=$(az identity show --name $MI_NAME --resource-group $RG --query clientId -o tsv)
MI_RESOURCE_ID=$(az identity show --name $MI_NAME --resource-group $RG --query id -o tsv)
MI_PRINCIPAL=$(az identity show --name $MI_NAME --resource-group $RG --query principalId -o tsv)

# 5. Grant the MI Storage Blob Data Reader
SA_ID=$(az storage account list --resource-group brewbase-dev-data-rg --query "[0].id" -o tsv)
az role assignment create --assignee $MI_PRINCIPAL \
  --role "Storage Blob Data Reader" --scope $SA_ID

# 6. Create Kubernetes service account (namespace: brewbase)
kubectl create namespace brewbase
kubectl create serviceaccount worker-sa --namespace brewbase
kubectl annotate serviceaccount worker-sa --namespace brewbase \
  azure.workload.identity/client-id=$MI_CLIENT_ID

# 7. Create federated credential
OIDC_ISSUER=$(az aks show --name $CLUSTER_NAME --resource-group $RG \
  --query "oidcIssuerProfile.issuerUrl" -o tsv)
az identity federated-credential create \
  --name brewbase-worker-federated \
  --identity-name $MI_NAME \
  --resource-group $RG \
  --issuer $OIDC_ISSUER \
  --subject "system:serviceaccount:brewbase:worker-sa" \
  --audiences "api://AzureADTokenExchange"

# 8. Verify RBAC
kubectl auth can-i list pods --namespace brewbase --as="$(az ad signed-in-user show --query userPrincipalName -o tsv)"
```

## 8. Hands-on lab

See [labs/LAB19_An_AKS_cluster_with_Entra_integration_and_workload_identity/README.md](../labs/LAB19_An_AKS_cluster_with_Entra_integration_and_workload_identity/README.md).

**Goal:** Provision a Free-tier AKS cluster with Entra integration, Azure RBAC, attach the ACR, deploy the Brewbase chart, and configure workload identity for the worker to read a blob without secrets.

**Success criteria:**
- `kubectl auth can-i` results match the access matrix
- Worker pod reads a blob without secrets: logs show successful read
- Local accounts disabled: `az aks get-credentials --admin` fails

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Local accounts not disabled | `az aks get-credentials --admin` gives cluster-admin | Add `--disable-local-accounts` on creation or `az aks update --disable-local-accounts` |
| AcrPull not assigned to kubelet identity | `ImagePullBackOff` | Use `az aks update --attach-acr $ACR_NAME` |
| OIDC issuer not enabled | Federated credentials cannot be created | Enable `--enable-oidc-issuer` on cluster creation; cannot be enabled on existing cluster in all versions |
| Pod serviceaccount not annotated | Workload identity token not injected | Add `azure.workload.identity/client-id` annotation to the service account |
| Azure RBAC role scope is cluster not namespace | Developer has cluster-wide access | Scope the role assignment to `$AKS_ID/namespaces/<namespace>` |

## 10. Best practices

1. **Disable local accounts in production** — local credentials bypass Entra ID and RBAC; there is no way to audit which person used them.
2. **Use Azure RBAC for Kubernetes over ClusterRoleBindings** — roles integrate with Entra ID groups; removing a person from the group revokes access immediately.
3. **Workload identity, not pod identity** — the deprecated pod-managed identity (aad-pod-identity) is replaced by workload identity; never use the old approach for new clusters.
4. **System node pool for Kubernetes components, user node pools for workloads** — prevents a resource-hungry workload from starving kube-system pods.
5. **Set a maintenance window and upgrade channel** — AKS automatically patches node OS vulnerabilities; a maintenance window avoids unexpected reboots during business hours.

## 11. Knowledge check

1. Azure RBAC for Kubernetes replaces:
   a) The Kubernetes API server  b) YAML-defined ClusterRoleBindings for Entra ID users and groups  c) The kubelet's local authentication  d) The pod security policy

2. Workload identity federation allows a pod to access Azure resources by:
   a) Mounting an Azure service principal secret into the pod  b) Exchanging a Kubernetes service account token for an Azure AD token via OIDC  c) Using the node's system-assigned managed identity  d) Requiring a certificate stored in Key Vault

3. The `--attach-acr` flag on `az aks create` assigns which role?
   a) AcrPush on the ACR  b) AcrPull on the ACR to the cluster's kubelet identity  c) Contributor on the ACR  d) AcrDelete on the ACR

4. The minimum AKS tier for a 99.9 % SLA on the control plane is:
   a) Free  b) Standard  c) Premium  d) Dedicated

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Add a second node pool (`brewbase-user-pool`) with `Standard_D4s_v3` VMs, tainted with `workload=brewbase:NoSchedule`, and a node selector in the worker pod spec that selects it.
2. Configure the `stable` upgrade channel on the cluster and set a maintenance window for Saturday 02:00-06:00 UTC.
3. Run `kubectl auth can-i` as a member of the `brewbase-devs` group and confirm they cannot create deployments in `kube-system` but can list pods in `brewbase`.

## 13. Lesson summary

AKS with Entra ID integration, Azure RBAC, and workload identity provides a secure, auditable Kubernetes environment. The Free tier is sufficient for learning; Standard adds the SLA and Defender. Azure CNI Overlay assigns pod IPs without consuming VNet addresses. Workload identity replaces pod-managed identity; pods exchange a Kubernetes service account token for an Azure AD token. Local accounts must be disabled in production; Entra ID groups map to Kubernetes RBAC via Azure role assignments. Brewbase's AKS cluster now has the worker reading storage with no secrets in the pod spec.

## 14. Further learning

- [AKS documentation](https://learn.microsoft.com/en-us/azure/aks/)
- [AKS workload identity](https://learn.microsoft.com/en-us/azure/aks/workload-identity-overview)
- [Azure RBAC for Kubernetes](https://learn.microsoft.com/en-us/azure/aks/manage-azure-rbac)
- [AKS network plugins](https://learn.microsoft.com/en-us/azure/aks/concepts-network)
