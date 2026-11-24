# LAB07 — Hub-and-spoke for Brewbase

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L07  
**Tier:** cloud-free  
**Estimated time:** 60 minutes

## Objective

Create the hub VNet, peer it to the dev spoke, associate NAT Gateway with `app-subnet`, and verify the peering state and stable outbound IP.

## Prerequisites

- Completed LAB06 (`brewbase-dev-vnet` exists with five subnets)

## Steps

### 1. Create a public IP for NAT Gateway

```bash
RG="brewbase-dev-network-rg"
LOC="eastus"
az network public-ip create --resource-group $RG \
  --name brewbase-dev-natgw-pip --sku Standard \
  --allocation-method Static --location $LOC --tags env=dev
```

### 2. Create NAT Gateway

```bash
az network nat gateway create \
  --resource-group $RG --name brewbase-dev-natgw \
  --public-ip-addresses brewbase-dev-natgw-pip \
  --idle-timeout 10 --location $LOC
```

### 3. Associate NAT Gateway with app-subnet

```bash
az network vnet subnet update \
  --resource-group $RG --vnet-name brewbase-dev-vnet \
  --name app-subnet --nat-gateway brewbase-dev-natgw
```

### 4. Create hub VNet

```bash
az network vnet create --resource-group $RG \
  --name brewbase-hub-vnet --address-prefix 10.0.0.0/16 \
  --subnet-name firewall-subnet --subnet-prefix 10.0.1.0/26 \
  --location $LOC --tags env=shared team=platform project=brewbase
az network vnet subnet create --resource-group $RG \
  --vnet-name brewbase-hub-vnet \
  --name AzureBastionSubnet --address-prefix 10.0.2.0/27
```

### 5. Peer hub ↔ dev spoke

```bash
# Hub → Dev
az network vnet peering create --resource-group $RG \
  --name hub-to-dev --vnet-name brewbase-hub-vnet \
  --remote-vnet brewbase-dev-vnet \
  --allow-vnet-access --allow-forwarded-traffic
# Dev → Hub
az network vnet peering create --resource-group $RG \
  --name dev-to-hub --vnet-name brewbase-dev-vnet \
  --remote-vnet brewbase-hub-vnet \
  --allow-vnet-access --allow-forwarded-traffic
```

### 6. Verify

```bash
az network vnet peering list --resource-group $RG \
  --vnet-name brewbase-dev-vnet \
  --query "[].{name:name,state:peeringState}" -o table
# Both peerings should show Connected

az network vnet subnet show --resource-group $RG \
  --vnet-name brewbase-dev-vnet --name app-subnet \
  --query "natGateway.id" -o tsv
# Should return the NAT Gateway resource ID
```

## Verification

- Peering state: `Connected` on both sides
- `app-subnet` has `natGateway` configured
- A VM deployed in `app-subnet` exits via the NAT Gateway's static public IP

## Clean up

Keep the hub and peerings — they are used in subsequent network labs.
