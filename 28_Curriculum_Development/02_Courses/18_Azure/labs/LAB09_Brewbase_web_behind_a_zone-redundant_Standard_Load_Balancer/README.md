# LAB09 — Brewbase web behind a zone-redundant Standard Load Balancer

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L09  
**Tier:** cloud-paid  
**Estimated time:** 90 minutes

## Objective

Deploy two VMs in separate availability zones, create a zone-redundant Standard Load Balancer with an HTTP health probe on `/readyz`, stop one VM, and verify that traffic continues without failures.

## Prerequisites

- Completed LAB06 (`brewbase-dev-vnet` with `web-subnet` and `app-subnet`)

## Steps

### 1. Create two VMs in different zones

```bash
RG="brewbase-dev-app-rg"
VNET_RG="brewbase-dev-network-rg"
LOC="eastus"

for ZONE in 1 2; do
  az vm create \
    --resource-group $RG \
    --name "brewbase-dev-web-vm0${ZONE}" \
    --image Ubuntu2204 --size Standard_B2s \
    --zone $ZONE \
    --vnet-name brewbase-dev-vnet --vnet-resource-group $VNET_RG \
    --subnet web-subnet --public-ip-address "" --nsg "" \
    --custom-data @cloud-init-web.yaml \
    --no-wait
done
```

### 2. Create zone-redundant Standard Load Balancer

```bash
az network public-ip create \
  --resource-group $RG --name brewbase-lb-pip \
  --sku Standard --allocation-method Static --zone 1 2 3 --location $LOC

az network lb create \
  --resource-group $RG --name brewbase-dev-lb --sku Standard \
  --frontend-ip-name brewbase-web-frontend \
  --public-ip-address brewbase-lb-pip \
  --backend-pool-name brewbase-web-pool

az network lb probe create \
  --resource-group $RG --lb-name brewbase-dev-lb \
  --name http-readyz --protocol Http --port 80 --path /readyz

az network lb rule create \
  --resource-group $RG --lb-name brewbase-dev-lb \
  --name http-rule --protocol Tcp \
  --frontend-port 80 --backend-port 80 \
  --frontend-ip-name brewbase-web-frontend \
  --backend-pool-name brewbase-web-pool \
  --probe-name http-readyz
```

### 3. Add VMs to the backend pool

```bash
for ZONE in 1 2; do
  NIC=$(az vm show -g $RG -n "brewbase-dev-web-vm0${ZONE}" \
    --query networkProfile.networkInterfaces[0].id -o tsv)
  az network nic ip-config address-pool add \
    --resource-group $RG --nic-name $(basename $NIC) \
    --ip-config-name ipconfig1 \
    --lb-name brewbase-dev-lb \
    --address-pool brewbase-web-pool
done
```

### 4. Test failover

```bash
LB_IP=$(az network public-ip show \
  --resource-group $RG --name brewbase-lb-pip --query ipAddress -o tsv)

# Start a request loop in the background
while true; do curl -s -o /dev/null -w "%{http_code}\n" http://$LB_IP/; sleep 1; done &

# Stop VM in zone 1 — traffic should continue via zone 2
az vm stop --resource-group $RG --name brewbase-dev-web-vm01
# Expected: no 5xx responses in the loop; probe marks the VM as unhealthy
```

## Verification

- Load Balancer health probe shows one backend healthy after stopping zone-1 VM
- curl loop shows 200 responses throughout the failover

## Clean up

```bash
az group delete --name $RG --yes --no-wait
```
