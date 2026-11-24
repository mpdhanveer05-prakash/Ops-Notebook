# LAB11 — Brewbase web on a VM and then a scale set

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L11  
**Tier:** cloud-free  
**Estimated time:** 90 minutes

## Objective

Deploy a B-series Ubuntu VM with no public IP, install the Azure Monitor Agent via a data collection rule, then replace it with a two-instance Flexible VMSS. Trigger an auto-scale scale-out and observe it complete.

## Prerequisites

- Completed LAB06 (`brewbase-dev-vnet` exists)
- Completed LAB07 (Azure Bastion deployed in `AzureBastionSubnet`)

## Steps

### 1. Deploy a B-series VM with no public IP

```bash
RG="brewbase-dev-app-rg"
VNET_RG="brewbase-dev-network-rg"
LOC="eastus"

az group create --name $RG --location $LOC --tags env=dev project=brewbase
az vm create \
  --resource-group $RG --name brewbase-dev-web-vm01 \
  --image Ubuntu2204 --size Standard_B2s --zone 1 \
  --vnet-name brewbase-dev-vnet --vnet-resource-group $VNET_RG \
  --subnet web-subnet --public-ip-address "" --nsg "" \
  --assign-identity \
  --custom-data cloud-init-web.yaml \
  --generate-ssh-keys
```

### 2. Install Azure Monitor Agent via data collection rule

```bash
# In the portal: Monitoring > Data Collection Rules > Create
# - Platform type: Linux; Add data source: Performance Counters (Basic)
# - Target: Log Analytics workspace
# - Add Resource: the VM above
# CLI alternative:
az vm extension set \
  --resource-group $RG --vm-name brewbase-dev-web-vm01 \
  --name AzureMonitorLinuxAgent \
  --publisher Microsoft.Azure.Monitor \
  --version 1.0
```

### 3. Create a Flexible VMSS

```bash
az vmss create \
  --resource-group $RG --name brewbase-dev-web-vmss \
  --image Ubuntu2204 --vm-sku Standard_B2s \
  --orchestration-mode Flexible --zones 1 2 3 \
  --vnet-name brewbase-dev-vnet --vnet-resource-group $VNET_RG \
  --subnet web-subnet --public-ip-address "" \
  --instance-count 2 --custom-data cloud-init-web.yaml
```

### 4. Configure auto-scale

```bash
az monitor autoscale create \
  --resource-group $RG --name brewbase-dev-web-autoscale \
  --resource brewbase-dev-web-vmss \
  --resource-type Microsoft.Compute/virtualMachineScaleSets \
  --min-count 2 --max-count 6 --count 2

az monitor autoscale rule create \
  --resource-group $RG --autoscale-name brewbase-dev-web-autoscale \
  --condition "Percentage CPU > 70 avg 5m" \
  --scale out 2 --cooldown 5

az monitor autoscale rule create \
  --resource-group $RG --autoscale-name brewbase-dev-web-autoscale \
  --condition "Percentage CPU < 30 avg 10m" \
  --scale in 1 --cooldown 10
```

### 5. Trigger a scale-out (simulate CPU spike)

```bash
# From inside a VM via Bastion:
# yes > /dev/null &  # run a CPU spike for a few minutes
# Observe: az vmss list-instances --resource-group $RG --name brewbase-dev-web-vmss
```

## Verification

- VMSS shows three availability zones in its zone list
- Auto-scale rule shows scale-out threshold at 70% CPU
- After CPU spike: instance count increases from 2

## Clean up

```bash
az group delete --name $RG --yes --no-wait
```
