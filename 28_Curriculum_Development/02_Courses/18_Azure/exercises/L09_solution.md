---
lesson: C18-L09
type: solution
---

# L09 Solution — Zone-redundant Standard Load Balancer for Brewbase

```bash
RG="brewbase-dev-app-rg"
LOC="eastus"

# 1. Create zone-redundant public IP
az network public-ip create \
  --resource-group $RG --name brewbase-lb-pip \
  --sku Standard --allocation-method Static \
  --zone 1 2 3 --location $LOC

# 2. Create Standard Load Balancer
az network lb create \
  --resource-group $RG --name brewbase-dev-lb \
  --sku Standard \
  --frontend-ip-name brewbase-web-frontend \
  --public-ip-address brewbase-lb-pip \
  --backend-pool-name brewbase-web-pool

# 3. Create health probe on /readyz
az network lb probe create \
  --resource-group $RG --lb-name brewbase-dev-lb \
  --name http-readyz --protocol Http \
  --port 80 --path /readyz

# 4. Create load-balancing rule
az network lb rule create \
  --resource-group $RG --lb-name brewbase-dev-lb \
  --name http-rule --protocol Tcp \
  --frontend-port 80 --backend-port 80 \
  --frontend-ip-name brewbase-web-frontend \
  --backend-pool-name brewbase-web-pool \
  --probe-name http-readyz

# 5. Verify health probe status (after adding VMs to backend pool)
az network lb show --resource-group $RG --name brewbase-dev-lb \
  --query "probes[].{name:name,protocol:protocol,port:port,path:requestPath}" -o table
```
