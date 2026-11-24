---
id: C18-L23
title: "Azure DevOps and delivering to Azure"
course: C18
module: C18-M5
lesson_number: 23
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 105
---

## 1. Lesson introduction

Brewbase's inventory-api is deployed manually today. Azure DevOps provides the pipeline that automates the build-test-deploy cycle. This lesson surveys Azure DevOps services (Boards, Repos, Pipelines, Artifacts, Test Plans), creates a workload identity federation service connection so the pipeline authenticates to Azure without a client secret, and runs a provided YAML pipeline that builds and deploys the inventory-api to App Service with an environment approval gate. GitHub Actions with OIDC is covered as the alternative path.

## 2. Prerequisites

- Completed L16 (inventory-api on App Service), L02 (Entra ID and service principals)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Describe Azure DevOps organisations, projects, and service connections
2. Create a workload identity federation service connection scoped to a resource group
3. Run a YAML pipeline that deploys to App Service with an environment approval
4. Compare Azure Pipelines and GitHub Actions for deploying to Azure

## 4. Conceptual explanation

### Azure DevOps services

| Service | Purpose |
|---|---|
| **Boards** | Agile project management (backlogs, sprints, kanban) |
| **Repos** | Git hosting (alternative to GitHub) |
| **Pipelines** | CI/CD YAML or classic pipelines |
| **Artifacts** | NuGet, npm, Maven, Docker package feeds |
| **Test Plans** | Manual and exploratory testing |

### Workload identity federation (service connection)

Old method: service connection stored a client secret in Azure DevOps. The secret expired and had to be rotated manually.

New method: workload identity federation (OIDC). Azure DevOps requests a short-lived token from its OIDC issuer; the service principal has a federated credential that trusts that issuer. No secret is stored anywhere.

```
Pipeline → Azure DevOps OIDC issuer → federated credential on SP → Azure AD token
```

### Environments and approvals

An environment in Azure Pipelines groups deployment targets. An approval check on the environment requires a named person to approve before the pipeline proceeds to that stage. This creates a manual gate between staging and production.

### Azure Pipelines vs GitHub Actions for Azure deployments

| | Azure Pipelines | GitHub Actions |
|---|---|---|
| Hosting | Azure DevOps | GitHub |
| Auth to Azure | WIF service connection | azure/login with OIDC |
| Self-hosted agents | Azure agent pools | GitHub self-hosted runners |
| Free parallel jobs | 1 (may require request) | 2000 min/month |
| Integration | Azure Boards, Test Plans | GitHub Issues, PRs |

Both are valid; the choice depends on where the code is hosted and the team's existing tooling.

## 5. Architecture and working principles

```mermaid
graph TD
    Dev[Developer pushes\nto main branch] --> Pipeline[Azure Pipelines\nYAML pipeline]
    Pipeline --> Build[Build .NET inventory-api\naz acr build OR dotnet publish]
    Build --> StageDeploy[Deploy to staging slot\naz webapp deploy --slot staging]
    StageDeploy --> Approval[Environment approval\nteam lead approves]
    Approval --> SwapSlot[Swap staging → production\naz webapp deployment slot swap]
    Pipeline -->|WIF service connection| SP[Service principal\nno stored secret]
    SP -->|short-lived token| AzureAD[Entra ID]
    AzureAD --> App[App Service]
```

## 6. Real-world engineering examples

**Secret rotation failure:** A team used a classic service connection with a client secret that expired every 90 days. When the secret expired on a Friday evening, the pipeline failed and no deployment was possible until Monday. Switching to workload identity federation eliminated the secret entirely; the token is obtained at runtime and cannot expire between pipeline runs.

**Environment approval:** A financial services company added a mandatory approval gate to their production environment in Azure Pipelines. The approval required two senior engineers. When an accidental config change was about to be deployed, the approvers caught it in the pipeline diff before it reached production.

**Brewbase context:** The inventory-api pipeline builds with `dotnet publish`, deploys to the staging slot, and waits for approval before swapping to production. The service connection has `Contributor` only on the `brewbase-dev-app-rg` resource group.

## 7. Technical demonstration

```bash
# This lesson requires an Azure DevOps organisation; steps shown as CLI where available.
# Full pipeline setup requires the Azure DevOps web UI or the 'az devops' extension.

# 0. Install the Azure DevOps extension
az extension add --name azure-devops

# 1. Set the organisation
az devops configure --defaults \
  organization=https://dev.azure.com/<your-org> \
  project=Brewbase

# 2. Create a service connection with workload identity federation
# (Most easily done in the Azure DevOps portal: Project Settings → Service connections → New)
# az devops service-endpoint azurerm create \
#   --azure-rm-service-principal-assignment-type workloadidentity \
#   --azure-rm-subscription-id $(az account show --query id -o tsv) \
#   --azure-rm-subscription-name "Brewbase Dev" \
#   --azure-rm-tenant-id $(az account show --query tenantId -o tsv) \
#   --name brewbase-azure-connection

# 3. Create an environment with approval
# az devops environment create --name production
# Add approval check in the UI: Environments → production → Approvals and checks → Approvals

# 4. The provided inventory-api YAML pipeline (abbreviated)
cat << 'EOF'
# azure-pipelines.yml
trigger:
  branches:
    include: [main]

variables:
  azureServiceConnection: 'brewbase-azure-connection'
  appName: 'brewbase-dev-inventory-api'
  resourceGroup: 'brewbase-dev-app-rg'
  slotName: 'staging'

stages:
- stage: Build
  jobs:
  - job: Build
    pool:
      vmImage: ubuntu-latest
    steps:
    - task: UseDotNet@2
      inputs:
        packageType: sdk
        version: '8.x'
    - script: dotnet publish src/inventory-api -o $(Build.ArtifactStagingDirectory)
    - publish: $(Build.ArtifactStagingDirectory)
      artifact: drop

- stage: DeployStaging
  dependsOn: Build
  jobs:
  - deployment: DeployToStaging
    environment: staging
    strategy:
      runOnce:
        deploy:
          steps:
          - task: AzureWebApp@1
            inputs:
              azureSubscription: $(azureServiceConnection)
              appType: webApp
              appName: $(appName)
              slotName: $(slotName)
              package: $(Pipeline.Workspace)/drop

- stage: SwapProduction
  dependsOn: DeployStaging
  jobs:
  - deployment: Swap
    environment: production    # <-- has approval check
    strategy:
      runOnce:
        deploy:
          steps:
          - task: AzureAppServiceManage@0
            inputs:
              azureSubscription: $(azureServiceConnection)
              Action: 'Swap Slots'
              WebAppName: $(appName)
              ResourceGroupName: $(resourceGroup)
              SourceSlot: $(slotName)
EOF

# 5. GitHub Actions equivalent with OIDC (for comparison)
cat << 'EOF'
# .github/workflows/deploy.yml
name: Deploy inventory-api
on:
  push:
    branches: [main]

permissions:
  id-token: write
  contents: read

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
    - uses: actions/checkout@v4
    - uses: azure/login@v2
      with:
        client-id: ${{ secrets.AZURE_CLIENT_ID }}
        tenant-id: ${{ secrets.AZURE_TENANT_ID }}
        subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}
    - run: dotnet publish src/inventory-api -o ./publish
    - uses: azure/webapps-deploy@v3
      with:
        app-name: brewbase-dev-inventory-api
        slot-name: staging
        package: ./publish
EOF
```

## 8. Hands-on lab

See [labs/LAB23_Deploy_the_inventory_API_from_Azure_Pipelines_without_secrets/README.md](../labs/LAB23_Deploy_the_inventory_API_from_Azure_Pipelines_without_secrets/README.md).

**Goal:** Create an Azure DevOps project and a workload identity federation service connection scoped to `brewbase-dev-app-rg`, run the provided YAML pipeline with a production environment approval, and verify the deployment.

**Success criteria:**
- Pipeline run deploys a new version and shows "No secrets" in the service connection
- Approval gate fires before the swap stage
- `/readyz` returns 200 after the swap

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Classic service connection with expiring secret | Pipeline fails after 90 days | Migrate to workload identity federation service connection |
| Missing parallel job | Pipeline queues indefinitely | Request a free parallel job or use a self-hosted agent |
| Service connection scoped to subscription | Pipeline can delete any resource | Scope to the specific resource group only |
| Environment approval not configured | Pipeline skips to production | Add approval in Environments → <env> → Approvals and checks |
| azure/login OIDC not wired in GitHub Actions | 401 from Azure | Add `permissions: id-token: write` to the workflow and configure the federated credential |

## 10. Best practices

1. **Workload identity federation only** — never create service connections that store client secrets; federated credentials rotate automatically via the OIDC token exchange.
2. **Scope service connections to a resource group** — a service connection scoped to a subscription can delete any resource; least-privilege means the narrowest scope that works.
3. **Use environments for production** — environment approval gates add human review without slowing down staging deployments.
4. **Separate pipelines for build and release** — a build pipeline produces an artifact; a release pipeline deploys it. This separates concerns and allows re-deploying without rebuilding.
5. **Use self-hosted agents for private deployments** — a Microsoft-hosted agent cannot reach resources behind private endpoints; use a self-hosted agent in the app VNet.

## 11. Knowledge check

1. Workload identity federation for Azure Pipelines service connections stores:
   a) A client secret in Azure DevOps  b) No secret — the pipeline requests a short-lived token at runtime  c) A certificate in Key Vault  d) A SAS token

2. An Azure Pipelines environment with an approval check:
   a) Automatically deploys when tests pass  b) Requires a named approver to confirm before the pipeline proceeds to that stage  c) Blocks all deployments  d) Runs in a separate subscription

3. For a GitHub Actions workflow to authenticate to Azure with OIDC, the workflow needs:
   a) `permissions: id-token: write`  b) A client secret in GitHub Secrets  c) An SSH key  d) The azure/login action v1

4. The recommended way to deploy Brewbase's inventory-api to App Service via pipeline is:
   a) `az webapp deploy` in a Bash step with Contributor on the subscription  b) `AzureWebApp@1` task with a WIF service connection scoped to the resource group  c) FTP deployment  d) Manual sync via Kudu

**Answers:** 1-b, 2-b, 3-a, 4-b

## 12. Practical assignment

1. Add a `what-if` Bicep deployment step to the pipeline before the actual deployment, so the team can review infrastructure changes in the pipeline output.
2. Configure pipeline branch policies: require two approvals on the `main` branch before merging, and require the CI pipeline to pass.
3. Set up a self-hosted Azure Pipelines agent on a VM in `app-subnet` and re-run the pipeline through it, reaching the App Service private endpoint.

## 13. Lesson summary

Azure DevOps provides Boards, Repos, Pipelines, Artifacts, and Test Plans for the full software delivery lifecycle. Workload identity federation service connections authenticate to Azure without stored secrets — the OIDC token is requested at runtime. Environment approval gates add manual review before production deployments. GitHub Actions with OIDC is a valid alternative. The inventory-api YAML pipeline now builds, deploys to staging, waits for approval, and swaps to production with no credentials stored anywhere.

## 14. Further learning

- [Azure DevOps documentation](https://learn.microsoft.com/en-us/azure/devops/)
- [Workload identity federation for service connections](https://learn.microsoft.com/en-us/azure/devops/pipelines/library/connect-to-azure)
- [Azure Pipelines YAML reference](https://learn.microsoft.com/en-us/azure/devops/pipelines/yaml-schema/)
- [GitHub Actions with OIDC for Azure](https://docs.github.com/en/actions/security-for-github-actions/security-hardening-your-deployments/configuring-openid-connect-in-azure)
