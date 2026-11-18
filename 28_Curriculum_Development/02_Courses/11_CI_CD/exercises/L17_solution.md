# C11-L17 Promote inventory-api through three environments: reference solution

The reference `azure-pipelines.yml` and VM setup scripts are in `labs/LAB17_Promote_Inventory_API_Through_Three_Environments/` (not a new lab — this is in the existing labs directory structure).

## Pipeline structure

```yaml
trigger:
  branches:
    include: [main, feature/*]

stages:
  - stage: Build
    jobs:
      - job: BuildAndPublish
        pool:
          name: Default
        steps:
          - task: UseDotNet@2
            inputs:
              version: '8.x'
          - script: dotnet publish inventory-api/src -c Release -o $(Build.ArtifactStagingDirectory)/app
          - script: docker build -t inventory-api:$(Build.BuildNumber) inventory-api/
          - script: echo "sha256:$(docker inspect --format='{{index .Id}}' inventory-api:$(Build.BuildNumber))" > $(Build.ArtifactStagingDirectory)/digest.txt
          - publish: $(Build.ArtifactStagingDirectory)
            artifact: drop

  - stage: Dev
    dependsOn: Build
    jobs:
      - deployment: DeployDev
        environment: brewbase-dev.inventory-api-vm
        strategy:
          runOnce:
            deploy:
              steps:
                - download: current
                  artifact: drop
                - script: |
                    DIGEST=$(cat $(Pipeline.Workspace)/drop/digest.txt)
                    docker pull nexus.local:5000/inventory-api@$DIGEST
                    docker compose -f /app/docker-compose.yml up -d inventory-api

  - stage: Staging
    dependsOn: Dev
    condition: and(succeeded(), eq(variables['Build.SourceBranch'], 'refs/heads/main'))
    jobs:
      - deployment: DeployStaging
        environment: brewbase-staging.inventory-api-vm
        strategy:
          runOnce:
            deploy:
              steps:
                - download: current
                  artifact: drop
                - script: |
                    DIGEST=$(cat $(Pipeline.Workspace)/drop/digest.txt)
                    docker compose -f /app/docker-compose.yml up -d inventory-api

  - stage: Production
    dependsOn: Staging
    condition: and(succeeded(), eq(variables['Build.SourceBranch'], 'refs/heads/main'))
    jobs:
      - deployment: DeployProd
        environment: brewbase-prod.inventory-api-vm
        strategy:
          runOnce:
            deploy:
              steps:
                - download: current
                  artifact: drop
                - script: |
                    DIGEST=$(cat $(Pipeline.Workspace)/drop/digest.txt)
                    docker compose -f /app/docker-compose.yml up -d inventory-api
```

## Checks configured on environments

- `brewbase-staging`: Branch control — allowed branches: `refs/heads/main`
- `brewbase-prod`: Manual approval by ops lead; Branch control — `refs/heads/main`; Business hours: Mon–Fri 09:00–17:00

## Marking the lab

- Production shows the same artifact version (digest) as staging in the deployment history.
- A pipeline triggered from a feature branch cannot reach the staging stage (branch control check blocks it; the stage shows "Failed checks").
- Redeploying the previous run from the deployment history restores the previous version within 5 minutes (timed by the marker).
