---
lesson: C18-L11
type: solution
---

# L11 Solution — Deploying a Brewbase VM and VMSS

```bash
RG="brewbase-dev-app-rg"
VNET_RG="brewbase-dev-network-rg"
LOC="eastus"

# 1. Deploy Brewbase orders-api VM without a public IP
az vm create \
  --resource-group $RG \
  --name brewbase-dev-app-vm01 \
  --image Ubuntu2204 \
  --size Standard_D2s_v3 \
  --vnet-name brewbase-dev-vnet \
  --vnet-resource-group $VNET_RG \
  --subnet app-subnet \
  --public-ip-address "" \
  --nsg "" \
  --assign-identity \
  --zone 1

# 2. Create a Flexible VMSS for the React frontend
az vmss create \
  --resource-group $RG \
  --name brewbase-dev-web-vmss \
  --image Ubuntu2204 \
  --vm-sku Standard_D2s_v3 \
  --orchestration-mode Flexible \
  --zones 1 2 3 \
  --vnet-name brewbase-dev-vnet \
  --vnet-resource-group $VNET_RG \
  --subnet web-subnet \
  --public-ip-address "" \
  --load-balancer brewbase-dev-lb \
  --instance-count 3

# 3. Configure auto-scale: scale out at 70% CPU, scale in at 30%
az monitor autoscale create \
  --resource-group $RG \
  --name brewbase-dev-web-autoscale \
  --resource brewbase-dev-web-vmss \
  --resource-type Microsoft.Compute/virtualMachineScaleSets \
  --min-count 2 --max-count 10 --count 3

az monitor autoscale rule create \
  --resource-group $RG \
  --autoscale-name brewbase-dev-web-autoscale \
  --condition "Percentage CPU > 70 avg 5m" \
  --scale out 2 --cooldown 5

az monitor autoscale rule create \
  --resource-group $RG \
  --autoscale-name brewbase-dev-web-autoscale \
  --condition "Percentage CPU < 30 avg 10m" \
  --scale in 1 --cooldown 10

# 4. Connect via Bastion (interactive — run in portal or CLI with --auth-type)
az network bastion ssh \
  --resource-group $VNET_RG \
  --name brewbase-dev-bastion \
  --target-resource-id $(az vm show -g $RG -n brewbase-dev-app-vm01 --query id -o tsv) \
  --auth-type ssh-key \
  --username azureuser \
  --ssh-key ~/.ssh/id_rsa
```
