# LAB22 — Raise Brewbase's secure score

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L22  
**Tier:** cloud-free  
**Estimated time:** 60 minutes

## Objective

Review the Brewbase subscription's Defender for Cloud Secure Score. Remediate three high-impact recommendations: enforce HTTPS-only on App Service, disable public blob access on all storage accounts, and ensure all VMs have the Azure Monitor Agent installed. Record the before and after scores.

## Prerequisites

- Completed LAB16 (App Service), LAB12 (storage account), LAB11 (VM)

## Steps

### 1. Record the baseline Secure Score

```bash
az security secure-score-controls list \
  --query "sort_by(@, &score.percentage) | reverse(@) | \
    [0:5].{control:displayName, score:score.percentage, max:score.max}" \
  -o table
# Record the current score
```

### 2. List active high-severity recommendations

```bash
az security task list \
  --query "[?securityTaskParameters.severity=='High'].{name:name,state:state,resourceId:resourceId}" \
  -o table
```

### 3. Remediate — enforce HTTPS on all App Service apps

```bash
for APP in $(az webapp list --resource-group brewbase-dev-app-rg --query "[].name" -o tsv); do
  az webapp update --resource-group brewbase-dev-app-rg --name $APP --https-only true
  echo "HTTPS-only enabled on $APP"
done
```

### 4. Remediate — disable public blob access on all storage accounts

```bash
for ACCT in $(az storage account list --query "[?starts_with(name,'brewbase')].name" -o tsv); do
  RG=$(az storage account show --name $ACCT --query resourceGroup -o tsv)
  az storage account update \
    --resource-group $RG --name $ACCT \
    --allow-blob-public-access false
  echo "Public blob access disabled on $ACCT"
done
```

### 5. Remediate — verify AMA is installed on all VMs

```bash
for VM in $(az vm list --resource-group brewbase-dev-app-rg --query "[].name" -o tsv); do
  EXTENSIONS=$(az vm extension list \
    --resource-group brewbase-dev-app-rg --vm-name $VM \
    --query "[?name=='AzureMonitorLinuxAgent'].name" -o tsv)
  if [ -z "$EXTENSIONS" ]; then
    echo "Installing AMA on $VM..."
    az vm extension set \
      --resource-group brewbase-dev-app-rg --vm-name $VM \
      --name AzureMonitorLinuxAgent \
      --publisher Microsoft.Azure.Monitor --version 1.0
  fi
done
```

### 6. Record the new Secure Score (after ~24 hours)

```bash
# Defender for Cloud re-evaluates on a ~24 hour cycle
az security secure-score-controls list \
  --query "[0:3].{control:displayName, score:score.percentage}" -o table
# Score should be higher than baseline
```

## Verification

- All App Service apps: `httpsOnly = true`
- All storage accounts: `allowBlobPublicAccess = false`
- All VMs: AMA extension installed
- Secure Score: increased from baseline

## Clean up

No separate clean up — resources are shared with subsequent labs.
