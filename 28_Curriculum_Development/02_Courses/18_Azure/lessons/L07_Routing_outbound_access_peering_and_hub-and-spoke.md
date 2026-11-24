---
id: C18-L07
title: "Routing, outbound access, peering and hub-and-spoke"
course: C18
module: C18-M2
lesson_number: 7
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 90
---

## 1. Lesson introduction

By default, subnets route to each other and to the internet. When Brewbase grows to multiple VNets — a shared-services hub, a dev spoke, a production spoke — traffic between VNets must be explicitly wired. NAT Gateway controls outbound internet access. User-defined routes (UDRs) force traffic through a Network Virtual Appliance (NVA) or Azure Firewall. VNet peering connects VNets without a gateway. This lesson builds the hub-and-spoke topology Brewbase will use in production.

## 2. Prerequisites

- Completed L06 (brewbase-dev-vnet with five subnets and NSGs)
- Network Contributor on `network-rg`

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create a NAT Gateway and attach it to a subnet for deterministic outbound IPs
2. Create a user-defined route table and force outbound traffic through a next hop
3. Create VNet peering between a hub and a spoke VNet
4. Explain the hub-and-spoke model and when to use it
5. Verify routing decisions with Network Watcher next-hop

## 4. Conceptual explanation

### System routes vs. user-defined routes

Azure creates system routes automatically:
- VNet address space → VNet
- `0.0.0.0/0` → Internet (default outbound)

A **user-defined route (UDR)** in a route table overrides system routes. Common UDR pattern: route `0.0.0.0/0` to an NVA or Azure Firewall private IP instead of the internet, forcing all outbound traffic through inspection.

### NAT Gateway

**NAT Gateway** gives a subnet a fixed public IP or prefix for outbound traffic. Without it, Azure assigns ephemeral IPs that change, complicating IP-based allowlisting in third-party systems (Stripe webhooks, Twilio, etc.). Brewbase uses NAT Gateway on `app-subnet` so the payment-processor allowlist is stable.

### VNet peering

**VNet peering** creates a low-latency, high-bandwidth connection between two VNets. Peering is non-transitive: Hub↔SpokeA and Hub↔SpokeB does not give SpokeA direct connectivity to SpokeB. For spoke-to-spoke traffic, route it through the hub (Azure Firewall or NVA) using UDRs.

### Hub-and-spoke topology

```
Shared-services hub VNet
  ├── Azure Firewall / NVA
  ├── Azure Bastion
  ├── VPN/ExpressRoute gateway
  └── DNS resolver

Peered to:
  ├── brewbase-dev VNet (spoke)
  └── brewbase-prod VNet (spoke)
```

The hub hosts shared infrastructure; spokes hold workloads. All spoke egress routes through the hub firewall.

## 5. Architecture and working principles

```mermaid
%% C18-D05 — Hub-and-spoke with peering and UDRs
graph TD
    Hub[Hub VNet\n10.0.0.0/16] -->|Peering| DevSpoke[brewbase-dev VNet\n10.10.0.0/16]
    Hub -->|Peering| ProdSpoke[brewbase-prod VNet\n10.20.0.0/16]
    Hub --> FW[Azure Firewall\n10.0.1.4]
    FW --> Internet[Internet]
    DevSpoke -->|UDR 0.0.0.0/0 → Firewall| FW
    DevSpoke --> NATGW[NAT Gateway\nPublic IP: 20.x.x.x]
    NATGW -->|app-subnet outbound| Internet
    Hub --> Bastion[Azure Bastion]
    Bastion -->|SSH/RDP| DevSpoke
```

## 6. Real-world engineering examples

**Outbound IP instability:** A logistics company's API gateway required their cloud provider's IP on an allowlist. Azure's ephemeral SNAT IPs changed after a VM scale event, breaking the allowlist. NAT Gateway with a static public IP prefix solved it.

**Spoke-to-spoke routing:** Two teams deployed spoke VNets and peered both to the hub. When Team A tried to reach Team B's internal API, traffic failed because peering is not transitive. Adding a UDR on each spoke routing the other spoke's CIDR through the hub firewall solved it.

**Brewbase context:** `app-subnet` uses NAT Gateway so the payment processor can allowlist a stable IP. Dev and prod spokes both peer to the shared hub which hosts Azure Bastion and DNS.

## 7. Technical demonstration

```bash
RG="brewbase-dev-network-rg"
LOC="eastus"

# 1. Create a public IP for NAT Gateway
az network public-ip create \
  --resource-group $RG --name brewbase-dev-natgw-pip \
  --sku Standard --allocation-method Static --location $LOC

# 2. Create NAT Gateway
az network nat gateway create \
  --resource-group $RG --name brewbase-dev-natgw \
  --public-ip-addresses brewbase-dev-natgw-pip \
  --idle-timeout 10 --location $LOC

# 3. Associate NAT Gateway with app-subnet
az network vnet subnet update \
  --resource-group $RG --vnet-name brewbase-dev-vnet \
  --name app-subnet \
  --nat-gateway brewbase-dev-natgw

# 4. Create a hub VNet (shared services)
az network vnet create \
  --resource-group $RG \
  --name brewbase-hub-vnet \
  --address-prefix 10.0.0.0/16 \
  --subnet-name firewall-subnet \
  --subnet-prefix 10.0.1.0/26 \
  --location $LOC

# 5. Peer hub to dev spoke
az network vnet peering create \
  --resource-group $RG \
  --name hub-to-dev \
  --vnet-name brewbase-hub-vnet \
  --remote-vnet brewbase-dev-vnet \
  --allow-vnet-access \
  --allow-forwarded-traffic

az network vnet peering create \
  --resource-group $RG \
  --name dev-to-hub \
  --vnet-name brewbase-dev-vnet \
  --remote-vnet brewbase-hub-vnet \
  --allow-vnet-access \
  --allow-forwarded-traffic

# 6. Verify peering state
az network vnet peering list \
  --resource-group $RG \
  --vnet-name brewbase-dev-vnet \
  --query "[].{name:name,state:peeringState,remoteVnet:remoteVirtualNetwork.id}" -o table

# 7. Check effective routes on a subnet (requires a VM NIC)
# az network nic show-effective-route-table --resource-group <app-rg> --name <nic-name> -o table
```

## 8. Hands-on lab

See [labs/LAB07_Hub-and-spoke_for_Brewbase/README.md](../labs/LAB07_Hub-and-spoke_for_Brewbase/README.md).

**Goal:** Create the hub VNet, peer it to the dev spoke, associate NAT Gateway with `app-subnet`, and verify the peering state.

**Success criteria:**
- Both peerings show `Connected`
- `app-subnet` shows `natGateway` in `az network vnet subnet show`
- A test VM in `app-subnet` exits via the NAT Gateway IP, not an ephemeral SNAT IP

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Peering only one direction | Peering state: `Initiated` on one side, `Disconnected` | Create both hub→spoke and spoke→hub peerings |
| Non-transitive peering not accounted for | Spoke-to-spoke traffic fails | Add UDRs routing spoke CIDRs through hub firewall |
| NAT Gateway and Load Balancer outbound rules conflict | Outbound uses unexpected IP | NAT Gateway takes precedence over LB outbound rules; remove LB outbound rules |
| UDR attached to wrong subnet | Traffic not routed as expected | `az network route-table list` and confirm subnet association |
| Overlapping address spaces in peered VNets | Peering creation fails | Plan non-overlapping CIDRs before provisioning |

## 10. Best practices

1. **Reserve a `/16` for each VNet** — even if you only use a few `/24` subnets now, the address space allows future growth without re-IPing.
2. **Use NAT Gateway for all outbound internet from app-tier** — deterministic IPs matter for allowlisting; ephemeral SNAT is not production-grade.
3. **Keep peering non-transitive by design** — route spoke-to-spoke traffic through the hub firewall for visibility and control.
4. **Tag route tables the same as the subnets they serve** — `route-table: app-subnet-rt` with tag `subnet=app` avoids confusion.
5. **Test effective routes with `az network nic show-effective-route-table`** — don't assume; verify what the NIC actually sees.

## 11. Knowledge check

1. VNet peering is:
   a) Transitive by default  b) Non-transitive; spoke-to-spoke requires routing through the hub  c) Only available within the same region  d) Limited to two VNets per subscription

2. A NAT Gateway provides:
   a) Inbound NAT from the internet  b) Deterministic outbound public IPs for a subnet  c) Private DNS resolution  d) DDoS protection

3. A UDR with destination `0.0.0.0/0` and next hop `10.0.1.4` (the firewall IP) will:
   a) Block all traffic  b) Route all outbound traffic through the firewall  c) Override all inbound NSG rules  d) Apply only to TCP traffic

4. Which service hosts shared infrastructure used by multiple spoke VNets?
   a) Spoke VNet  b) Hub VNet  c) Resource group  d) Management group

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Create a route table for `app-subnet` with a default route (`0.0.0.0/0`) to a next hop of `10.0.1.4` (simulated NVA IP). Associate it with `app-subnet` and verify effective routes.
2. Create a second spoke VNet `brewbase-staging-vnet` (`10.11.0.0/16`) and peer it to the hub. Verify that the dev spoke cannot directly reach the staging spoke.
3. Use `az network watcher next-hop` to determine the next hop from a VM in `app-subnet` to `8.8.8.8` after the UDR is applied.

## 13. Lesson summary

Azure routing starts with system routes and is overridden by UDRs. NAT Gateway gives subnets stable outbound public IPs. VNet peering connects VNets with low latency but is non-transitive — hub-and-spoke with UDRs routes all spoke traffic through a central firewall. The Brewbase dev VNet now has NAT Gateway on `app-subnet` and is peered to a shared hub VNet ready for Bastion and DNS.

## 14. Further learning

- [Azure Virtual Network routing](https://learn.microsoft.com/en-us/azure/virtual-network/virtual-networks-udr-overview)
- [NAT Gateway documentation](https://learn.microsoft.com/en-us/azure/nat-gateway/nat-overview)
- [VNet peering](https://learn.microsoft.com/en-us/azure/virtual-network/virtual-network-peering-overview)
- [Hub-and-spoke network topology in Azure](https://learn.microsoft.com/en-us/azure/architecture/reference-architectures/hybrid-networking/hub-spoke)
