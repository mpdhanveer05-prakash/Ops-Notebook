# LAB23 — Deploy the inventory API from Azure Pipelines without secrets

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L23  
**Tier:** cloud-free  
**Estimated time:** 90 minutes

## Objective

Create an Azure DevOps project, create a workload identity federation service connection (no client secret), write a pipeline that builds the inventory API and deploys to the staging slot, then swaps to production after a manual approval gate on the `brewbase-production` environment.

## Prerequisites

- Completed LAB16 (App Service with staging slot)
- An Azure DevOps organisation (free tier is sufficient)

## Steps

### 1. Create a service connection with workload identity federation

```bash
# In Azure DevOps: Project settings > Service connections > New > Azure Resource Manager
# Authentication: Workload Identity Federation (automatic)
# Scope: Resource Group: brewbase-dev-app-rg
# Service connection name: brewbase-dev-wif
```

### 2. Create pipeline environments

```bash
# In Azure DevOps: Pipelines > Environments
# Create: brewbase-staging (no approvals)
# Create: brewbase-production (add approval: require 1 approver)
```

### 3. Import the pipeline YAML

```yaml
# azure-pipelines.yml (save to repo root)
trigger:
  branches:
    include: [main]

variables:
  azureSubscription: 'brewbase-dev-wif'
  appName: 'brewbase-dev-inventory-api'
  resourceGroup: 'brewbase-dev-app-rg'

stages:
  - stage: Build
    jobs:
      - job: BuildAndTest
        pool: { vmImage: ubuntu-latest }
        steps:
          - task: UseDotNet@2
            inputs: { version: '8.x' }
          - script: dotnet build src/inventory-api/ -c Release
          - script: dotnet test src/inventory-api.Tests/
          - task: DotNetCoreCLI@2
            inputs:
              command: publish
              arguments: -c Release -o $(Build.ArtifactStagingDirectory)
              projects: src/inventory-api/
          - publish: $(Build.ArtifactStagingDirectory)
            artifact: drop

  - stage: DeployStaging
    dependsOn: Build
    jobs:
      - deployment: Deploy
        environment: brewbase-staging
        pool: { vmImage: ubuntu-latest }
        strategy:
          runOnce:
            deploy:
              steps:
                - download: current
                  artifact: drop
                - task: AzureWebApp@1
                  inputs:
                    azureSubscription: $(azureSubscription)
                    appType: webAppLinux
                    appName: $(appName)
                    deployToSlotOrASE: true
                    resourceGroupName: $(resourceGroup)
                    slotName: staging
                    package: '$(Pipeline.Workspace)/drop/*.zip'

  - stage: SwapToProduction
    dependsOn: DeployStaging
    jobs:
      - deployment: Swap
        environment: brewbase-production
        pool: { vmImage: ubuntu-latest }
        strategy:
          runOnce:
            deploy:
              steps:
                - task: AzureCLI@2
                  inputs:
                    azureSubscription: $(azureSubscription)
                    scriptType: bash
                    scriptLocation: inlineScript
                    inlineScript: |
                      az webapp deployment slot swap \
                        --resource-group $(resourceGroup) \
                        --name $(appName) \
                        --slot staging --target-slot production
```

### 4. Run the pipeline

Push a change to `main`, watch the pipeline run through Build → DeployStaging, then approve the deployment to `brewbase-production`.

### 5. Verify production slot updated

```bash
curl -s "https://brewbase-dev-inventory-api.azurewebsites.net/healthz"
# Expected: {"status":"healthy","version":"<new-version>"}
```

## Verification

- Pipeline completed all three stages
- Production slot shows the new version
- No client secret stored in Azure DevOps service connection

## Clean up

No separate clean up — resources shared with subsequent labs.
