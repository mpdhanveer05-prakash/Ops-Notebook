---
id: C18-L08
title: "Private Link, private endpoints and private DNS"
course: C18
module: C18-M2
lesson_number: 8
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 90
---

## 1. Lesson introduction

By default, Azure PaaS services (Storage, PostgreSQL, Key Vault, Service Bus) are reachable from the public internet. Private Link creates a private endpoint — a NIC inside your VNet with a private IP — so traffic to those services never leaves the Azure backbone. Private DNS zones ensure your app resolves `brewbase.postgres.database.azure.com` to the private IP, not the public one. This lesson wires Brewbase's storage and database to the VNet.

## 2. Prerequisites

- Completed L06-L07 (brewbase-dev-vnet with data-subnet, hub VNet, peering)
- Contributor on `app-rg` and `data-rg`; Network Contributor on `network-rg`

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create a private endpoint for an Azure PaaS service
2. Create a private DNS zone and link it to a VNet
3. Add DNS records so the private endpoint is resolved by name
4. Disable public network access on a storage account and verify
5. Explain why private DNS links must be added to every peered VNet

## 4. Conceptual explanation

### Private Link vs. Service Endpoints

| Feature | Service endpoint | Private endpoint |
|---|---|---|
| Traffic path | Still exits via service's public IP | Stays on Azure backbone via private IP |
| Network exposure | Service IP restricted to VNet | Service has a NIC inside the VNet |
| DNS | Service's public FQDN resolves to public IP | Private DNS zone resolves FQDN to private IP |
| Cost | Free | ~$0.01/hr per endpoint |

Private endpoints are the recommended approach for production workloads.

### How private DNS zones work

1. You create a private DNS zone, e.g., `privatelink.blob.core.windows.net`
2. You link the zone to the VNet (virtual network link)
3. Azure adds an A record: `<storage-account>.privatelink.blob.core.windows.net` → `10.10.3.5`
4. The storage account's public DNS (`<account>.blob.core.windows.net`) has a CNAME to the privatelink FQDN
5. Inside the VNet, DNS resolves to the private IP; outside, it still resolves to the public IP (unless public access is disabled)

### Private DNS zone names (required)

| Service | Zone name |
|---|---|
| Storage (blob) | `privatelink.blob.core.windows.net` |
| PostgreSQL | `privatelink.postgres.database.azure.com` |
| Key Vault | `privatelink.vaultcore.azure.net` |
| Container Registry | `privatelink.azurecr.io` |

## 5. Architecture and working principles

```mermaid
%% C18-D06 — Private endpoint DNS resolution path
sequenceDiagram
    participant App as Container App (app-subnet)
    participant DNS as Azure DNS (168.63.129.16)
    participant PrivDNS as Private DNS Zone
    participant PE as Private Endpoint (data-subnet)
    participant SA as Storage Account

    App->>DNS: resolve brewbasestorage.blob.core.windows.net
    DNS->>PrivDNS: CNAME → privatelink.blob.core.windows.net
    PrivDNS-->>DNS: A record → 10.10.3.5
    DNS-->>App: 10.10.3.5
    App->>PE: TCP to 10.10.3.5:443
    PE->>SA: forwarded on Azure backbone
    SA-->>PE: response
    PE-->>App: response
```

## 6. Real-world engineering examples

**Data exfiltration prevention:** A financial services company required all data transfers to stay on the Azure backbone. Private endpoints plus disabled public access ensured no blob could be downloaded from outside the VNet, even with a valid SAS token (the connection would be refused at the network level).

**DNS resolution across peered VNets:** A multi-team organisation had three spoke VNets all needing access to a shared Key Vault. They linked the private DNS zone to all three VNets — without the link, spokes resolved Key Vault to the public IP even with peering in place.

**Brewbase context:** `brewbase-dev-storage` and the PostgreSQL server both get private endpoints in `data-subnet`. Public access is disabled on both. Only resources in the VNet can reach them.

## 7. Technical demonstration

```bash
RG_NET="brewbase-dev-network-rg"
RG_DATA="brewbase-dev-data-rg"
LOC="eastus"

# 1. Create a storage account
az storage account create \
  --name brewbasedevstorage$RANDOM \
  --resource-group $RG_DATA --location $LOC \
  --sku Standard_LRS --kind StorageV2 \
  --tags env=dev team=data project=brewbase
SA_NAME=$(az storage account list --resource-group $RG_DATA --query "[0].name" -o tsv)
SA_ID=$(az storage account show --name $SA_NAME --resource-group $RG_DATA --query id -o tsv)

# 2. Create private DNS zone for blob storage
az network private-dns zone create \
  --resource-group $RG_NET \
  --name "privatelink.blob.core.windows.net"

# 3. Link private DNS zone to dev VNet
az network private-dns link vnet create \
  --resource-group $RG_NET \
  --zone-name "privatelink.blob.core.windows.net" \
  --name "link-dev-vnet" \
  --virtual-network brewbase-dev-vnet \
  --registration-enabled false

# 4. Create private endpoint
az network private-endpoint create \
  --name brewbase-storage-pe \
  --resource-group $RG_NET \
  --vnet-name brewbase-dev-vnet \
  --subnet data-subnet \
  --private-connection-resource-id $SA_ID \
  --group-id blob \
  --connection-name "brewbase-storage-connection" \
  --location $LOC

# 5. Create DNS zone group (auto-registers A record)
az network private-endpoint dns-zone-group create \
  --resource-group $RG_NET \
  --endpoint-name brewbase-storage-pe \
  --name default \
  --private-dns-zone "privatelink.blob.core.windows.net" \
  --zone-name "privatelink.blob.core.windows.net"

# 6. Disable public access
az storage account update --name $SA_NAME --resource-group $RG_DATA \
  --public-network-access Disabled

# 7. Verify private IP
az network private-endpoint show \
  --name brewbase-storage-pe --resource-group $RG_NET \
  --query "customDnsConfigs[].{fqdn:fqdn,ip:ipAddresses}" -o table
```

## 8. Hands-on lab

See [labs/LAB08_Brewbase_storage_reachable_only_from_the_VNet/README.md](../labs/LAB08_Brewbase_storage_reachable_only_from_the_VNet/README.md).

**Goal:** Create a storage account with a private endpoint in `data-subnet`, link the private DNS zone, disable public access, and verify resolution from inside and outside the VNet.

**Success criteria:**
- `nslookup <storage>.blob.core.windows.net` from inside a VNet VM resolves to `10.10.3.x`
- Accessing the storage from your laptop (outside VNet) returns `403 Forbidden` (public access disabled)

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| DNS zone not linked to peered spoke | App in spoke VNet resolves to public IP | Link the private DNS zone to each spoke VNet |
| Wrong group ID for private endpoint | "InvalidPrivateLinkServiceConnectionState" | Use `az network private-link-resource list --id <resource-id>` to find valid group IDs |
| Public access disabled before private endpoint ready | App cannot reach service | Create endpoint and verify DNS resolution before disabling public access |
| Missing DNS zone group | Private endpoint has private IP but no DNS record | Add a DNS zone group after creating the endpoint |
| NSG blocks port 443 on data-subnet | Endpoint unreachable | Add an NSG rule allowing HTTPS from app-subnet |

## 10. Best practices

1. **Always create the private DNS zone first** — the endpoint's DNS zone group auto-registers the A record when both exist.
2. **Link private DNS zones to all VNets that need resolution** — peering alone is not enough; each VNet must be linked.
3. **Disable public access after verifying private connectivity** — test from inside the VNet first; disabling public access locks you out from outside.
4. **Use one DNS zone per service type** — one `privatelink.blob.core.windows.net` zone serves all storage accounts.
5. **Store the private endpoint IP in an Azure Monitor dashboard** — if the IP changes (rare), you want visibility.

## 11. Knowledge check

1. What is the key difference between a service endpoint and a private endpoint?
   a) Service endpoints are free; private endpoints cost money  b) Private endpoints give the service a NIC inside your VNet  c) Service endpoints work with PostgreSQL; private endpoints do not  d) They are functionally identical

2. After creating a private endpoint, what must you create for the app to resolve the service by name to the private IP?
   a) An NSG rule  b) A private DNS zone linked to the VNet  c) A route table  d) A peering

3. If a spoke VNet has a private endpoint but the DNS zone is not linked to the spoke:
   a) Resolution fails entirely  b) Resolution returns the public IP  c) Resolution returns `127.0.0.1`  d) Resolution uses the hub's DNS server

4. The recommended group ID for a Storage Account blob private endpoint is:
   a) `storage`  b) `account`  c) `blob`  d) `dfs`

**Answers:** 1-b, 2-b, 3-b, 4-c

## 12. Practical assignment

1. Create a private DNS zone `privatelink.vaultcore.azure.net` and link it to the dev VNet (preparation for the Key Vault lab in L13).
2. Add an NSG rule to `data-nsg` allowing HTTPS (port 443) inbound from `app-subnet` (required for the blob storage private endpoint).
3. Use `nslookup` or `Resolve-DnsName` from inside a VM in `app-subnet` to verify that the storage account FQDN resolves to a private IP.

## 13. Lesson summary

Private endpoints create a NIC inside your VNet so PaaS service traffic stays on the Azure backbone. Private DNS zones resolve the service's public FQDN to the private IP — the zone must be linked to every VNet that needs resolution. After verifying private connectivity, disable public network access to prevent direct internet access. Brewbase's storage account is now accessible only from within the VNet.

## 14. Further learning

- [Azure Private Link documentation](https://learn.microsoft.com/en-us/azure/private-link/private-link-overview)
- [Private endpoints overview](https://learn.microsoft.com/en-us/azure/private-link/private-endpoint-overview)
- [Private DNS zones with private endpoints](https://learn.microsoft.com/en-us/azure/private-link/private-endpoint-dns)
- [Azure Private Link FAQ](https://learn.microsoft.com/en-us/azure/private-link/private-link-faq)
