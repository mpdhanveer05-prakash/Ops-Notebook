---
id: C18-L20
title: "Troubleshooting: Brewbase will not start on the platform"
course: C18
module: C18-M4
lesson_number: 20
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Brewbase is deployed to three platforms — App Service, Azure Functions, and Container Apps — and none of them is responding. The symptoms are different: inventory shows 503, notifications are never sent, and orders-api has no running replica. Each failure has a different root cause in the platform configuration. This lesson teaches how to read platform diagnostics before looking at application logs, and covers the most common start-up failure patterns for each Azure compute platform.

## 2. Prerequisites

- Completed L16 (App Service), L17 (Functions), L18 (Container Apps)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose App Service container start failures using container logs and app setting status
2. Identify unresolved Key Vault references and fix them
3. Diagnose Azure Functions that never trigger due to connection or identity settings
4. Diagnose Container Apps revision provisioning failures including image pull errors

## 4. Conceptual explanation

### App Service: start-up failure hierarchy

```
1. Image pull (for container-based apps)
2. WEBSITES_PORT mismatch
3. Startup command error
4. Health check failure (keeps app in restart loop)
5. Key Vault reference not resolved (app starts but config fails)
```

Check in this order: `az webapp log tail` → Kudu `/api/logs/docker` → App Settings blade (Key Vault reference status).

### Functions: trigger not firing

The Functions host starts but the trigger is never activated. Common causes:
- Wrong `AzureWebJobsStorage` setting name (typo, missing `__accountName` suffix)
- Missing `Storage Queue Data Message Processor` role on the managed identity
- Queue trigger pointing to a non-existent queue

Check: host status page at `https://<funcapp>.scm.azurewebsites.net/api/health`, then function logs in Application Insights.

### Container Apps: revision not running

The revision status can be: `Provisioning`, `Deprovisioned`, `Deprovisioning`, `Failed`. Common causes:
- `ImagePullBackOff` — managed identity missing `AcrPull` on the registry
- `CrashLoopBackOff` — container crashes immediately (wrong startup command)
- Unhealthy — health probe fails; check the probe path and port

Check: `az containerapp revision show`, then `az containerapp logs show`.

## 5. Architecture and working principles

```mermaid
flowchart TD
    AppSvc[App Service 503] --> AppLogs{Container logs?}
    AppLogs -- Image pull error --> FixImage[Fix: check registry URL and MI]
    AppLogs -- Wrong port --> FixPort[Fix: set WEBSITES_PORT]
    AppLogs -- Key Vault failed --> FixKV[Fix: grant Key Vault Secrets User]
    FunctionApp[Function no trigger] --> FuncHost{Host healthy?}
    FuncHost -- No --> FixHost[Fix: AzureWebJobsStorage connection settings]
    FuncHost -- Yes --> FuncRole{Queue role?}
    FuncRole -- Missing --> FixRole[Fix: add Storage Queue Data Message Processor]
    ContainerApp[Container Apps no replica] --> RevState{Revision state?}
    RevState -- Failed/ImagePull --> FixACR[Fix: grant AcrPull to MI on ACR]
    RevState -- CrashLoop --> FixStartup[Fix: startup command or port]
```

## 6. Real-world engineering examples

**WEBSITES_PORT wrong:** A team deployed a FastAPI app that listened on port 8000 but App Service defaulted to probing port 80. The app appeared to start (logs showed FastAPI starting up) but every request got 502. Setting `WEBSITES_PORT=8000` fixed it.

**Key Vault reference resolution delay:** A team added a Key Vault reference to an app setting and restarted the app immediately. The reference showed "Initializing" for about 90 seconds then "Resolved". Restarting before resolution completes causes the app to see the literal reference string, not the secret value.

**Container Apps AcrPull missing:** A developer rotated the managed identity used for the Container Apps environment. The new identity did not have `AcrPull` on the registry. All revisions went to `Failed` within a few minutes. `az containerapp logs show --revision <name>` showed `401 Unauthorized` from the registry.

## 7. Technical demonstration

```bash
# APP SERVICE DIAGNOSIS
# 1. Stream container logs
az webapp log tail \
  --name brewbase-dev-inventory-api \
  --resource-group brewbase-dev-app-rg

# 2. Check Key Vault reference status (looks for "Failed" or "Initializing")
az webapp config appsettings list \
  --name brewbase-dev-inventory-api \
  --resource-group brewbase-dev-app-rg \
  --query "[].{name:name,value:value}" -o table

# 3. Set WEBSITES_PORT if container listens on non-standard port
az webapp config appsettings set \
  --name brewbase-dev-inventory-api \
  --resource-group brewbase-dev-app-rg \
  --settings WEBSITES_PORT=8080

# FUNCTIONS DIAGNOSIS
# 4. Check host status (Kudu)
# GET https://brewbase-dev-notifications-fn.scm.azurewebsites.net/api/health

# 5. Check app settings for queue trigger connection
az functionapp config appsettings list \
  --name brewbase-dev-notifications-fn \
  --resource-group brewbase-dev-app-rg \
  --query "[?name=='AzureWebJobsStorage' || starts_with(name,'AzureWebJobsStorage')]" -o table

# 6. Check RBAC for the function's MI
MI_PRINCIPAL=$(az functionapp identity show \
  --name brewbase-dev-notifications-fn \
  --resource-group brewbase-dev-app-rg \
  --query principalId -o tsv)
az role assignment list --assignee $MI_PRINCIPAL \
  --query "[].{role:roleDefinitionName,scope:scope}" -o table

# CONTAINER APPS DIAGNOSIS
# 7. List revisions and their status
az containerapp revision list \
  --name brewbase-orders-api \
  --resource-group brewbase-dev-app-rg \
  --query "[].{name:name,status:properties.healthState,replicas:properties.replicas}" -o table

# 8. Show revision detail (for the failed revision)
FAILED_REV=$(az containerapp revision list \
  --name brewbase-orders-api --resource-group brewbase-dev-app-rg \
  --query "[?properties.healthState=='Unhealthy'].name | [0]" -o tsv)
az containerapp revision show \
  --name $FAILED_REV --app brewbase-orders-api \
  --resource-group brewbase-dev-app-rg

# 9. Stream Container Apps logs (last 20 lines of system logs)
az containerapp logs show \
  --name brewbase-orders-api \
  --resource-group brewbase-dev-app-rg \
  --revision $FAILED_REV \
  --type system \
  --tail 20
```

## 8. Hands-on lab

See [labs/LAB20_Three_Brewbase_services_that_will_not_start/README.md](../labs/LAB20_Three_Brewbase_services_that_will_not_start/README.md).

**Goal:** A setup script deploys the inventory-api with the wrong port and an unresolved Key Vault reference, a function with a wrong connection setting, and a Container Apps revision whose MI lacks `AcrPull`. From the symptoms, diagnose and fix all three.

**Success criteria:**
- Validation script passes all three checks
- Incident note with symptom, evidence, and fix for each failure
- All resource groups deleted and verified

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Restarting App Service before Key Vault reference resolves | App reads literal reference string, not secret | Wait 2-3 min after adding reference before restarting |
| Checking application logs before platform logs | Misleading application-level errors | Always start with platform diagnostics (container logs, host status, revision state) |
| Fixing identity but not restarting the app | App still uses cached (old) token | Restart the app or redeploy to force token refresh |
| AcrPull granted at wrong scope | Image pull still fails | Grant `AcrPull` on the ACR resource itself, not the resource group |
| Wrong `--target-port` in Container Apps | 502 / health check fails | Set `--target-port` to match the port the container listens on |

## 10. Best practices

1. **Read platform diagnostics first** — application logs depend on the app starting; platform logs (container pull, port binding, health check) are available even when the app crashes immediately.
2. **Use the Key Vault reference status blade** — the portal shows each reference as Resolved, Failed, or Initializing; this is faster than log parsing.
3. **Enable health check on /readyz** — without a health check, App Service marks a crashing app as "Running"; with a health check, it shows "Unhealthy" and stops routing traffic.
4. **Keep revision names stable** — use `--revision-suffix` with a semantic name; `az containerapp logs show --revision <name>` requires the name.
5. **Write an incident note immediately** — platform start-up failures are often re-introduced by the same misconfiguration; a note with the fix prevents the next person from spending an hour re-discovering it.

## 11. Knowledge check

1. An App Service app shows HTTP 502. The first diagnostic step is:
   a) Restart the app service plan  b) Stream container logs with `az webapp log tail`  c) Re-deploy the application  d) Check the VNet integration subnet

2. A Key Vault reference in App Service settings shows "Failed (Forbidden)". The cause is:
   a) The vault is behind a private endpoint  b) The app's managed identity lacks `Key Vault Secrets User` on the vault  c) The reference syntax is wrong  d) The vault has purge protection enabled

3. A Container Apps revision is in state "Failed". The first diagnostic step is:
   a) Scale down and redeploy  b) Check the revision detail and system logs: `az containerapp logs show --type system`  c) Recreate the Container Apps environment  d) Restart the managed identity

4. An Azure Function trigger never fires. After confirming the host is healthy, the next check is:
   a) The function's Python syntax  b) Whether the managed identity has the required storage role  c) The Log Analytics workspace connection  d) The function timeout setting

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Intentionally set `WEBSITES_PORT=9999` on the inventory-api (which listens on 8080), confirm the 502, fix it, and document the MTTR.
2. Remove the `Key Vault Secrets User` role from the inventory-api's managed identity, restart the app, and observe how long it takes for the reference to show "Failed".
3. Break the Container Apps orders-api by removing `AcrPull` from its MI, force a new revision, and restore service. Time how long the revision stays in `Failed` state before the fix takes effect.

## 13. Lesson summary

Platform start-up failures require reading platform diagnostics before application logs: container pull logs, Key Vault reference status, the Functions host health endpoint, and Container Apps revision state. The three most common patterns are: wrong port (WEBSITES_PORT), missing data-plane role (Key Vault Secrets User, AcrPull), and wrong connection setting name (AzureWebJobsStorage). Each has a specific fix and a specific tool to confirm it. The incident note is the deliverable: symptom, evidence, cause, fix, and prevention.

## 14. Further learning

- [App Service container logs](https://learn.microsoft.com/en-us/azure/app-service/troubleshoot-diagnostic-logs)
- [App Service Key Vault references](https://learn.microsoft.com/en-us/azure/app-service/app-service-key-vault-references#rotation)
- [Functions host health endpoint](https://learn.microsoft.com/en-us/azure/azure-functions/functions-host-json)
- [Container Apps revision troubleshooting](https://learn.microsoft.com/en-us/azure/container-apps/troubleshooting)
