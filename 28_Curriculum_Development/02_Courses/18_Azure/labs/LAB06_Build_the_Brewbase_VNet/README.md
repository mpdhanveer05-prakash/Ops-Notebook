# LAB06 — Build the Brewbase VNet

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L06  
**Tier:** cloud-free  
**Estimated time:** 45 minutes

## Objective

Create the five-subnet Brewbase VNet with three NSGs and appropriate rules. Verify that `data-nsg` blocks traffic from outside `app-subnet`.

## Prerequisites

- Completed LAB01-LAB05
- Network Contributor on `brewbase-dev-network-rg`

## Steps

### 1. Create the VNet and subnets

```bash
RG="brewbase-dev-network-rg"
LOC="eastus"

az network vnet create --resource-group $RG \
  --name brewbase-dev-vnet --address-prefix 10.10.0.0/16 --location $LOC \
  --tags env=dev team=platform project=brewbase

for SUBNET_NAME CIDR in \
  "web-subnet 10.10.1.0/24" \
  "app-subnet 10.10.2.0/24" \
  "data-subnet 10.10.3.0/24" \
  "mgmt-subnet 10.10.4.0/24" \
  "AzureBastionSubnet 10.10.5.0/27"; do
  az network vnet subnet create --resource-group $RG \
    --vnet-name brewbase-dev-vnet \
    --name $SUBNET_NAME --address-prefix $CIDR
done
```

### 2. Create NSGs

```bash
az network nsg create --resource-group $RG --name web-nsg  --location $LOC --tags env=dev
az network nsg create --resource-group $RG --name app-nsg  --location $LOC --tags env=dev
az network nsg create --resource-group $RG --name data-nsg --location $LOC --tags env=dev
```

### 3. Configure NSG rules

```bash
# web-nsg: allow HTTPS and HTTP inbound from internet
az network nsg rule create --resource-group $RG --nsg-name web-nsg \
  --name AllowHTTPS --priority 100 --direction Inbound \
  --source-address-prefixes Internet --destination-port-ranges 443 --protocol Tcp --access Allow
az network nsg rule create --resource-group $RG --nsg-name web-nsg \
  --name AllowHTTP --priority 110 --direction Inbound \
  --source-address-prefixes Internet --destination-port-ranges 80 --protocol Tcp --access Allow

# data-nsg: allow PostgreSQL from app-subnet only
az network nsg rule create --resource-group $RG --nsg-name data-nsg \
  --name AllowPostgresFromApp --priority 100 --direction Inbound \
  --source-address-prefixes 10.10.2.0/24 \
  --destination-port-ranges 5432 --protocol Tcp --access Allow
az network nsg rule create --resource-group $RG --nsg-name data-nsg \
  --name DenyAllInbound --priority 4096 --direction Inbound \
  --source-address-prefixes '*' --destination-port-ranges '*' --protocol '*' --access Deny
```

### 4. Associate NSGs with subnets

```bash
az network vnet subnet update --resource-group $RG --vnet-name brewbase-dev-vnet \
  --name web-subnet  --network-security-group web-nsg
az network vnet subnet update --resource-group $RG --vnet-name brewbase-dev-vnet \
  --name app-subnet  --network-security-group app-nsg
az network vnet subnet update --resource-group $RG --vnet-name brewbase-dev-vnet \
  --name data-subnet --network-security-group data-nsg
```

## Verification

```bash
az network vnet show --name brewbase-dev-vnet --resource-group $RG \
  --query "subnets[].name" -o table
# Should list 5 subnets

az network nsg rule list --resource-group $RG --nsg-name data-nsg -o table
# Should show AllowPostgresFromApp (priority 100) and DenyAllInbound (priority 4096)
```

## Clean up

Keep the VNet — it is used in all subsequent network labs.
