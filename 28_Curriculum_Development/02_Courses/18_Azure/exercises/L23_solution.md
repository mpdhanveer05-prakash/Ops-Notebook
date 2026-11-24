---
lesson: C18-L23
type: solution
---

# L23 Solution — Azure DevOps pipeline for Brewbase

```yaml
# azure-pipelines.yml — Brewbase inventory-api CI/CD

trigger:
  branches:
    include: [main]

variables:
  azureSubscription: 'brewbase-dev-wif'   # workload identity federation service connection
  appName: 'brewbase-dev-inventory-api'
  resourceGroup: 'brewbase-dev-app-rg'
  buildConfiguration: Release
  dotnetVersion: '8.x'

stages:
  - stage: Build
    jobs:
      - job: BuildAndTest
        pool: { vmImage: ubuntu-latest }
        steps:
          - task: UseDotNet@2
            inputs:
              version: $(dotnetVersion)

          - script: dotnet restore src/inventory-api/
            displayName: Restore

          - script: dotnet build --configuration $(buildConfiguration) src/inventory-api/
            displayName: Build

          - script: dotnet test --no-build src/inventory-api.Tests/
            displayName: Test

          - task: DotNetCoreCLI@2
            displayName: Publish
            inputs:
              command: publish
              arguments: --configuration $(buildConfiguration) --output $(Build.ArtifactStagingDirectory)
              projects: src/inventory-api/

          - publish: $(Build.ArtifactStagingDirectory)
            artifact: drop

  - stage: DeployStaging
    dependsOn: Build
    jobs:
      - deployment: DeployToStaging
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
                    package: $(Pipeline.Workspace)/drop/*.zip

  - stage: SwapToProduction
    dependsOn: DeployStaging
    jobs:
      - deployment: SwapSlot
        environment: brewbase-production    # requires human approval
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
                        --slot staging \
                        --target-slot production
```
