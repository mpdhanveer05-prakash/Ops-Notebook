# C11-LAB18: Dev, staging and production for orders-api

**Tier:** saas-free. **Cost:** Free (Azure DevOps free tier; self-hosted agent from C11-LAB13). **Time:** 60 to 90 minutes. **Automation:** manual.

## Objective

Extend the orders-api Azure Pipeline from C11-LAB13 to deploy to three environments: dev (automatic on every commit), staging (gate: all tests pass), and production (manual approval required). A single Docker image built in CI is promoted through every stage without rebuilding. Success: a commit triggers a full dev deploy automatically; staging waits for the gate; production waits for a named approver; rolling back production redeploys the previous image tag with one click.

## Environment and cost

- Azure DevOps organisation (free tier: five users, one Microsoft-hosted agent job per pipeline or use the self-hosted agent from C11-LAB13).
- Azure DevOps Environments (dev, staging, production) created in the project.
- Self-hosted agent from C11-LAB13 (Ubuntu 24.04 VM) for the deploy jobs.
- Two additional Ubuntu 24.04 VMs (or Docker contexts) acting as the staging and production hosts.

## Prerequisites

C11-L18 (the lesson), C11-LAB13 (Azure Pipelines CI for orders-api), and three reachable hosts (can be local VMs or WSL2 instances).

## What you will build

```text
azure-pipelines.yml
 ├── stage: CI
 │    ├── build (docker build, tag with $(Build.BuildId))
 │    └── push  (push to ACR or Docker Hub)
 ├── stage: DeployDev
 │    └── deployment: dev  (environment: dev; strategy: runOnce; automatic trigger)
 ├── stage: DeployStaging
 │    └── deployment: staging  (environment: staging; dependsOn: DeployDev; gate: all tests pass)
 └── stage: DeployProd
      └── deployment: prod  (environment: production; approval required; timeout 1h)
```

## Steps

1. **Create three Azure DevOps Environments** (Pipelines > Environments): `dev`, `staging`, `production`.
2. **Add a manual approval check** to the `production` environment (Approvals and checks > Approvals). Name yourself as approver.
3. **Add an automated gate** to the `staging` environment: a Query Azure Monitor Alerts check (or a simple invoke Azure Function / REST API check).
4. **Update `azure-pipelines.yml`** to add the three deployment stages. Use `environment: dev`, `environment: staging`, `environment: production` in each `deployment` task. Pass `$(Build.BuildId)` as the image tag through pipeline variables so each stage deploys the same image.
5. **Push a commit to main**. Confirm: dev deploys automatically; staging waits for the gate; production shows a pending approval notification.
6. **Approve the production deployment** in the pipeline UI. Confirm production deploys.
7. **Test rollback**: re-run the previous successful production stage from the pipeline history. Confirm the previous image tag is deployed.

## Common mistakes

- Rebuilding the Docker image in each deployment stage — the image tag changes and you are not promoting the same artifact.
- Using `condition: succeeded()` without `dependsOn:` — stages may run in parallel instead of sequentially.
- Forgetting to pass `$(Build.BuildId)` as a variable to the deploy stages — each stage uses `latest` and the rollback has no effect.

## Success criteria

- Dev deploys automatically on every commit without any approval.
- Staging waits until the gate condition is met before deploying.
- Production shows a pending approval and only deploys after the named approver clicks Approve.
- Rerunning the previous pipeline stage redeploys the previous image tag (confirmed by checking the running container's image digest).
