---
id: C18-L06
title: "Virtual networks and network security groups"
course: C18
module: C18-M2
lesson_number: 6
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 90
---

## 1. Lesson introduction

A Virtual Network (VNet) in Azure is the fundamental network isolation boundary. Everything Brewbase deploys lives inside a VNet, divided into subnets by tier — web, app, data, and management. Network Security Groups (NSGs) are stateful firewalls attached to subnets or NICs that control which traffic flows where. Getting the VNet topology right on day one avoids expensive re-architecting later.

## 2. Prerequisites

- Completed L01-L05
- `brewbase-dev-network-rg` exists in `eastus`
- Network Contributor or Contributor on `network-rg`

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create a VNet with an address space and multiple subnets
2. Write NSG rules using service tags and application security groups
3. Attach an NSG to a subnet and verify traffic flows
4. Explain the difference between subnet-level and NIC-level NSGs
5. Use Flow Logs and Network Watcher to verify NSG decisions

## 4. Conceptual explanation

### VNet address space and subnets

A VNet has one or more **address spaces** (CIDR blocks). Subnets carve portions of that space. For Brewbase we use `10.10.0.0/16`:

| Subnet | CIDR | Purpose |
|---|---|---|
| `web-subnet` | `10.10.1.0/24` | Load balancer and App Service integration |
| `app-subnet` | `10.10.2.0/24` | Container Apps, App Service |
| `data-subnet` | `10.10.3.0/24` | PostgreSQL, Storage private endpoints |
| `mgmt-subnet` | `10.10.4.0/24` | Bastion, management VMs |
| `AzureBastionSubnet` | `10.10.5.0/27` | Azure Bastion (required name) |

Subnets share the VNet's DNS and routing. A resource in `app-subnet` can reach a resource in `data-subnet` by default — NSG rules restrict this.

### NSG rules

An NSG rule has: priority (100-4096, lower = higher priority), direction (inbound/outbound), source, destination, protocol, port range, and action (Allow/Deny). Azure adds three default inbound rules and three default outbound rules that cannot be deleted.

### Service tags

Instead of IP addresses, use **service tags** like `Internet`, `AzureLoadBalancer`, `Sql.EastUS`, `Storage.EastUS`, `AppService`. These resolve to Azure's managed IP ranges and update automatically.

### Application security groups (ASGs)

ASGs let you group VMs by role (e.g., `asg-web`, `asg-app`) and reference the group in NSG rules, without hardcoding IP addresses. NSG rule: `source: asg-web → destination: asg-app, port 3000, Allow`.

## 5. Architecture and working principles

```mermaid
%% C18-D04 — Brewbase VNet with tier subnets and NSGs
graph TD
    Internet --> LB[Standard Load Balancer\n10.10.1.0/24 web-subnet]
    LB -->|NSG: allow 80/443 from Internet| App[Container App\n10.10.2.0/24 app-subnet]
    App -->|NSG: allow 5432 from app-subnet only| DB[PostgreSQL\n10.10.3.0/24 data-subnet]
    App -->|NSG: allow 6379 from app-subnet only| Cache[Azure Cache for Redis\n10.10.3.0/24 data-subnet]
    Mgmt[Bastion\n10.10.5.0/27] -->|NSG: allow 22/3389 from Bastion subnet| App
    NSG_Web[NSG: web-nsg] --> WebSubnet[web-subnet]
    NSG_App[NSG: app-nsg] --> AppSubnet[app-subnet]
    NSG_Data[NSG: data-nsg] --> DataSubnet[data-subnet]
```

## 6. Real-world engineering examples

**Subnet sprawl:** A startup put every resource in one large subnet (`10.0.0.0/8`). When they tried to add private endpoints, subnet-level NSG rules had to be rewritten from scratch. A three-tier subnet design from day one avoids this.

**Service tag precision:** Instead of allowing `0.0.0.0/0` inbound to a database subnet for backup jobs, using `AzureBackup` service tag permits only Azure Backup's IP ranges. The rule is self-maintaining.

**Brewbase context:** The data-subnet NSG allows inbound port 5432 (PostgreSQL) only from `app-subnet` and denies everything else. No internet traffic reaches the database directly.

## 7. Technical demonstration

```bash
RG="brewbase-dev-network-rg"
LOC="eastus"

# 1. Create the VNet
az network vnet create \
  --resource-group $RG \
  --name brewbase-dev-vnet \
  --address-prefix 10.10.0.0/16 \
  --location $LOC \
  --tags env=dev team=platform project=brewbase

# 2. Create subnets
az network vnet subnet create --resource-group $RG --vnet-name brewbase-dev-vnet \
  --name web-subnet    --address-prefix 10.10.1.0/24
az network vnet subnet create --resource-group $RG --vnet-name brewbase-dev-vnet \
  --name app-subnet    --address-prefix 10.10.2.0/24
az network vnet subnet create --resource-group $RG --vnet-name brewbase-dev-vnet \
  --name data-subnet   --address-prefix 10.10.3.0/24
az network vnet subnet create --resource-group $RG --vnet-name brewbase-dev-vnet \
  --name mgmt-subnet   --address-prefix 10.10.4.0/24
az network vnet subnet create --resource-group $RG --vnet-name brewbase-dev-vnet \
  --name AzureBastionSubnet --address-prefix 10.10.5.0/27

# 3. Create NSGs
az network nsg create --resource-group $RG --name web-nsg  --location $LOC
az network nsg create --resource-group $RG --name app-nsg  --location $LOC
az network nsg create --resource-group $RG --name data-nsg --location $LOC

# 4. Add NSG rules: web-nsg
az network nsg rule create --resource-group $RG --nsg-name web-nsg \
  --name AllowHTTPS --priority 100 --direction Inbound \
  --source-address-prefixes Internet --destination-port-ranges 443 --protocol Tcp --access Allow
az network nsg rule create --resource-group $RG --nsg-name web-nsg \
  --name AllowHTTP --priority 110 --direction Inbound \
  --source-address-prefixes Internet --destination-port-ranges 80 --protocol Tcp --access Allow
az network nsg rule create --resource-group $RG --nsg-name web-nsg \
  --name DenyAllInbound --priority 4096 --direction Inbound \
  --source-address-prefixes '*' --destination-port-ranges '*' --protocol '*' --access Deny

# 5. Add NSG rules: data-nsg
az network nsg rule create --resource-group $RG --nsg-name data-nsg \
  --name AllowPostgresFromApp --priority 100 --direction Inbound \
  --source-address-prefixes 10.10.2.0/24 \
  --destination-port-ranges 5432 --protocol Tcp --access Allow
az network nsg rule create --resource-group $RG --nsg-name data-nsg \
  --name DenyAllInbound --priority 4096 --direction Inbound \
  --source-address-prefixes '*' --destination-port-ranges '*' --protocol '*' --access Deny

# 6. Associate NSGs with subnets
az network vnet subnet update --resource-group $RG --vnet-name brewbase-dev-vnet \
  --name web-subnet  --network-security-group web-nsg
az network vnet subnet update --resource-group $RG --vnet-name brewbase-dev-vnet \
  --name app-subnet  --network-security-group app-nsg
az network vnet subnet update --resource-group $RG --vnet-name brewbase-dev-vnet \
  --name data-subnet --network-security-group data-nsg
```

## 8. Hands-on lab

See [labs/LAB06_Build_the_Brewbase_VNet/README.md](../labs/LAB06_Build_the_Brewbase_VNet/README.md).

**Goal:** Create the five-subnet VNet, three NSGs with appropriate rules, and verify that the data-nsg blocks traffic from outside `app-subnet`.

**Success criteria:**
- `az network vnet show --name brewbase-dev-vnet --resource-group brewbase-dev-network-rg` returns 5 subnets
- `az network nsg rule list --resource-group brewbase-dev-network-rg --nsg-name data-nsg -o table` shows rules allowing only `10.10.2.0/24` to port 5432

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Subnet CIDR overlap | "Overlapping address spaces" error | Plan CIDRs before creating; use `az network vnet check-ip-address` |
| Forgetting the deny-all rule | Lower-priority Allow rules ineffective; all traffic passes | Add `priority 4096 Deny *` explicitly (Azure defaults allow VNet-internal traffic) |
| NSG on NIC and subnet both | Traffic blocked unexpectedly | Both NSGs apply; both must allow; prefer subnet-level only |
| AzureBastionSubnet wrong name | Bastion creation fails | Must be exactly `AzureBastionSubnet` |
| Service tag not supported in region | Rule creation error | Check `az network list-service-tags --location eastus` |

## 10. Best practices

1. **Plan CIDR on paper before deploy** — a `/16` with `/24` subnets gives room for 254 resources per subnet and 256 subnets per VNet.
2. **Use service tags over IP ranges** — Microsoft manages the IP lists; your rules stay accurate as Azure expands.
3. **Subnet-level NSG for zone rules, NIC-level for exceptions** — most rules belong at the subnet; NIC overrides are a signal of inconsistent architecture.
4. **Enable NSG Flow Logs on all NSGs** — Flow Logs (stored in a Storage account) are the first tool for diagnosing unexpected drops or allows.
5. **Name rules descriptively** — `AllowPostgresFromApp` is clearer than `rule100`; you'll thank yourself during a 2 AM incident.

## 11. Knowledge check

1. Which subnet name is required for Azure Bastion?
   a) `bastion-subnet`  b) `AzureBastionSubnet`  c) `BastionSubnet`  d) `azure-bastion`

2. NSG rules are evaluated in what order?
   a) Outbound before inbound  b) By creation time  c) By priority number, lowest first  d) Allow rules before Deny rules

3. A service tag like `Sql.EastUS` represents:
   a) A single IP address for Azure SQL  b) The managed IP ranges for Azure SQL in East US  c) A virtual NIC inside Azure SQL  d) An NSG template for SQL

4. If a subnet NSG denies port 443 and a NIC NSG allows port 443:
   a) Traffic is allowed (NIC overrides subnet)  b) Traffic is denied (subnet denies it before the NIC)  c) Traffic is allowed (Allow overrides Deny)  d) The result is undefined

**Answers:** 1-b, 2-c, 3-b, 4-b

## 12. Practical assignment

1. Add an application security group `asg-app` and assign it to the `app-subnet`'s NSG rules, replacing the IP-based source `10.10.2.0/24` with the ASG.
2. Enable NSG Flow Logs for `data-nsg` to a storage account in `brewbase-dev-network-rg` with 7-day retention.
3. Use `az network watcher test-ip-flow` to verify that a VM in `app-subnet` can reach port 5432 in `data-subnet` and that a VM in `web-subnet` cannot.

## 13. Lesson summary

A VNet divides into subnets by tier (web, app, data, management). NSGs are stateful firewalls that evaluate rules by priority, using service tags instead of hard-coded IP ranges. NSGs at the subnet level enforce zone-to-zone rules; NIC-level NSGs handle exceptions. The Brewbase VNet now has four workload subnets and three NSGs enforcing the principle that only `app-subnet` can reach the database.

## 14. Further learning

- [Azure Virtual Network documentation](https://learn.microsoft.com/en-us/azure/virtual-network/)
- [NSG overview](https://learn.microsoft.com/en-us/azure/virtual-network/network-security-groups-overview)
- [Service tags for Azure services](https://learn.microsoft.com/en-us/azure/virtual-network/service-tags-overview)
- [NSG Flow Logs](https://learn.microsoft.com/en-us/azure/network-watcher/network-watcher-nsg-flow-logging-overview)
