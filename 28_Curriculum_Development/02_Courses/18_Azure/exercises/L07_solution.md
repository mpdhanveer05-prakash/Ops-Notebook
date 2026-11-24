# C18-L07 Practical Assignment Solution

## Task 1

```bash
RG="brewbase-dev-network-rg"
# Create route table
az network route-table create --resource-group $RG \
  --name app-subnet-rt --location eastus --tags env=dev
# Add default route to simulated NVA
az network route-table route create --resource-group $RG \
  --route-table-name app-subnet-rt \
  --name DefaultToNVA \
  --address-prefix 0.0.0.0/0 \
  --next-hop-type VirtualAppliance \
  --next-hop-ip-address 10.0.1.4
# Associate with app-subnet
az network vnet subnet update --resource-group $RG \
  --vnet-name brewbase-dev-vnet \
  --name app-subnet \
  --route-table app-subnet-rt
# Verify
az network vnet subnet show --resource-group $RG \
  --vnet-name brewbase-dev-vnet --name app-subnet \
  --query "{routeTable:routeTable.id}" -o table
```

## Task 2

```bash
# Create staging spoke
az network vnet create --resource-group $RG \
  --name brewbase-staging-vnet --address-prefix 10.11.0.0/16 \
  --subnet-name app-subnet --subnet-prefix 10.11.2.0/24 --location eastus
# Peer to hub both ways
az network vnet peering create --resource-group $RG \
  --name hub-to-staging --vnet-name brewbase-hub-vnet \
  --remote-vnet brewbase-staging-vnet --allow-vnet-access --allow-forwarded-traffic
az network vnet peering create --resource-group $RG \
  --name staging-to-hub --vnet-name brewbase-staging-vnet \
  --remote-vnet brewbase-hub-vnet --allow-vnet-access --allow-forwarded-traffic
# Verify dev-to-staging peering does NOT exist
az network vnet peering list --resource-group $RG --vnet-name brewbase-dev-vnet -o table
# dev-vnet should only show hub peering, NOT staging
```

## Task 3

```bash
# (Requires a running VM with Network Watcher agent)
az network watcher show-next-hop \
  --resource-group brewbase-dev-app-rg \
  --vm brewbase-dev-app-vm01 \
  --source-ip 10.10.2.4 \
  --dest-ip 8.8.8.8
# After UDR: nextHopType=VirtualAppliance, nextHopIpAddress=10.0.1.4
# Without UDR: nextHopType=Internet
```
