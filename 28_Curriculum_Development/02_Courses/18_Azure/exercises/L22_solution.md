---
lesson: C18-L22
type: solution
---

# L22 Solution — Security posture assessment for Brewbase

```bash
# 1. Check current Secure Score for the subscription
az security secure-score-controls list \
  --query "sort_by(@, &score.percentage) | reverse(@) | \
    [].{control:displayName, score:score.percentage, max:score.max}" \
  -o table

# 2. List active high-severity recommendations
az security task list \
  --query "[?securityTaskParameters.severity=='High'].{name:name,state:state}" \
  -o table

# 3. Enable Microsoft Defender for Servers on the subscription (paid plan)
az security pricing create \
  --name VirtualMachines \
  --tier standard

# 4. Run Prowler against the subscription (open-source, CI-friendly)
# Prerequisites: pip install prowler
# prowler azure --subscription-id $(az account show --query id -o tsv)

# 5. Apply a quick-win: enforce HTTPS-only on all App Service apps
for APP in $(az webapp list --query "[].name" -o tsv); do
  RG=$(az webapp show --name $APP --query resourceGroup -o tsv)
  az webapp update \
    --resource-group $RG \
    --name $APP \
    --https-only true
done

# 6. Enable just-in-time VM access (requires Defender for Servers)
az security jit-policy create \
  --resource-group brewbase-dev-app-rg \
  --location eastus \
  --name default \
  --virtual-machines '[{
    "id": "/subscriptions/.../resourceGroups/brewbase-dev-app-rg/providers/Microsoft.Compute/virtualMachines/brewbase-dev-app-vm01",
    "ports": [{"number": 22, "protocol": "*", "allowedSourceAddressPrefix": "*", "maxRequestAccessDuration": "PT3H"}]
  }]'
```
