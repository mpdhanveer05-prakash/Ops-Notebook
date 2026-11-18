---
id: C11-L17
course: C11
module: C11-M4
title: Multi-stage YAML CD with environments, approvals and checks
level: intermediate
type: hands-on
estimated_minutes: 240
prerequisites: [C11-L15, C11-L16]
environment: local-vm
cost: "Free (Azure DevOps free organisation; dev, staging and production are local Ubuntu 24.04 VMs registered as environment resources; no Azure subscription required)."
tools: ["Azure DevOps Services (free organisation)", "Azure Pipelines self-hosted agent", "Ubuntu 24.04 VMs (3)", "Docker Compose", "git, bash"]
diagrams: []
labs: [C11-LAB17]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Multi-stage YAML CD with environments, approvals and checks

## 1. Lesson introduction

The `inventory-api` image that C11-L16 builds is sitting in Nexus. Nobody can test it because it has never been deployed anywhere. Meanwhile the platform team has three concerns: they want to see the app working in dev before it reaches staging, a business stakeholder must approve the staging-to-production step, and the security team insists that production deployments can only come from a release branch. None of these is a code problem, all of them are governance problems, and Azure Pipelines solves them without a separate approval ticket or a manual gate spreadsheet.

This lesson builds a multi-stage CD pipeline that promotes the artifact from C11-L16 through dev, staging and production. Each environment is backed by a local Ubuntu 24.04 VM registered as an Azure Pipelines environment resource. You will add manual approvals, branch-control checks and a required-template check, write deployment jobs with lifecycle hooks, and understand why `runOnce`, `rolling` and `canary` deployment strategies differ.

**The problem this lesson solves:** shipping consistently and safely across three environments with pipeline-enforced governance, not tribal knowledge.

## 2. Prerequisites

- C11-L15: Azure Pipelines YAML, tasks, scripts, variables, self-hosted agents.
- C11-L16: the inventory-api CI pipeline and the image it publishes; version derivation from Git tags.
- Familiarity with YAML anchors is helpful but not required; the lesson uses template references instead.
- Three local Ubuntu 24.04 VMs (or one with separate namespaces) reachable from the Azure DevOps agent; Docker and Docker Compose installed on each.

**Self-check:**

1. What is the difference between a stage and a job in Azure Pipelines YAML? (A stage is a collection of related jobs; jobs inside a stage can run in parallel; stages run sequentially by default or according to `dependsOn`.)
2. What does a pipeline artifact do that a build artifact does not? (Pipeline artifacts survive across stages and runs and are stored in Azure Pipelines; build artifacts are attached to the run but accessed via the Artifacts tab.)
3. In deployment jobs, why does the lifecycle split into `preDeploy`, `deploy`, `routeTraffic` and `postRouteTraffic`? (So the strategy can skip or repeat individual phases; for example, `canary` runs `deploy` and `routeTraffic` twice, once for the small slice and once for the remainder.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Build a multi-stage pipeline that promotes one artifact from build to dev, staging and production using `dependsOn` and conditions.
2. Use Azure Pipelines environments with VM resources, deployment jobs, approvals and checks (manual approval, branch control, business hours, required template).
3. Govern pipelines with stage, job and step templates and extends templates with allowed resources.
4. Roll back by redeploying a previous run's artifact, and explain the deployment strategies deployment jobs support.

## 4. Conceptual explanation

### 4.1 Stages, dependsOn and conditions

An Azure Pipelines YAML file at the stage level looks like:

```yaml
stages:
  - stage: Build
    jobs: [...]

  - stage: Dev
    dependsOn: Build
    jobs: [...]

  - stage: Staging
    dependsOn: Dev
    condition: and(succeeded('Dev'), eq(variables['Build.SourceBranch'], 'refs/heads/main'))
    jobs: [...]

  - stage: Production
    dependsOn: Staging
    jobs: [...]
```

`dependsOn` names the upstream stages that must complete before this one starts. If nothing is listed, all stages run in parallel. `condition` is a Boolean expression evaluated at run time. `succeeded('Dev')` is a shorthand for `eq(stageDependencies.Dev.result, 'Succeeded')`. Conditions can combine stage results, variable values, branch names and more. A stage skipped by its condition shows as skipped in the UI; subsequent stages that depend on it use `succeededOrFailed()` or `always()` if they must run regardless.

**Pipeline artifacts between stages.** A `PublishPipelineArtifact@1` step in Build writes the image digest or a deployment bundle to the run's artifact store. A `DownloadPipelineArtifact@2` step in Dev, Staging and Production retrieves it. Because the artifact is immutable and identified by the run that produced it, every environment deploys the same bytes; no second build happens. The artifact name is the join point between stages.

### 4.2 Deployment jobs and lifecycle hooks

A regular job executes steps. A **deployment job** (`deployment:` keyword) executes steps inside lifecycle hooks with a named **strategy**. It records the deployment in the environment and supports rollback targeting.

```yaml
jobs:
  - deployment: DeployDev
    environment: brewbase-dev.inventory-api-vm
    strategy:
      runOnce:
        deploy:
          steps:
            - script: echo "deploy here"
```

The `environment` field is `<environment-name>.<resource-name>` when the environment contains VM resources. The lifecycle hooks for `runOnce` are:

| Hook | Runs | Purpose |
|---|---|---|
| `preDeploy` | once | health checks, drain traffic, notify monitoring |
| `deploy` | once | stop old container, pull image, start new container |
| `routeTraffic` | once | send traffic to the new version |
| `postRouteTraffic` | once | smoke tests, alerting warmup |
| `on.failure` | on failure of any hook | rollback steps |
| `on.success` | on success of all hooks | cleanup, notifications |

**Strategies.** Azure deployment jobs support three:

| Strategy | What it does | When to use |
|---|---|---|
| `runOnce` | deploys to all resources in the environment once | dev, staging, simple production |
| `rolling` | deploys to batches of resources, `maxParallel` at a time | zero-downtime across a fleet of VMs |
| `canary` | deploys to `increments` percentage of resources, then the remainder | gradual traffic shift on a fleet |

For `rolling` and `canary`, the hooks run once per batch or increment. The lab uses `runOnce` throughout because each environment is a single VM.

### 4.3 Environments, VM resources and approvals

An **environment** in Azure DevOps is a named collection of resources (VMs, Kubernetes namespaces) with a deployment history. You create it in Pipelines > Environments, add VM resources by running a registration script on the target machine, and configure approvals and checks on the environment.

**Registering a VM.** On the environment's Resources tab, choose "Add resource", select "Virtual machines", copy the script and run it on the Ubuntu VM. The script installs the Azure Pipelines deployment agent and registers the VM as a resource in the environment. The pipeline then targets the resource with `environment: brewbase-dev.inventory-api-vm`.

**Approvals and checks.** Checks run before the deployment job on an environment starts. Available checks:

| Check | What it gates |
|---|---|
| **Manual approval** | A named approver must click Approve |
| **Branch control** | The source branch must match a pattern (e.g. `refs/heads/main`) |
| **Business hours** | Deployment window: days of week and time range |
| **Required template** | The job must come from a named pipeline template |
| **Invoke REST API** | An external service must return success |

Checks are configured per environment, not per pipeline, so every pipeline that targets that environment is subject to the same checks. A production environment with "manual approval by the ops lead" and "branch must be main" enforces the rule across all teams without each team needing to remember to add the step.

### 4.4 Templates and extends for governance

**Step templates** (`steps:`) and **job templates** (`jobs:`) let you share reusable logic:

```yaml
# templates/deploy-compose.yml
parameters:
  - name: composeFile
    type: string
  - name: serviceName
    type: string

steps:
  - script: |
      docker compose -f ${{ parameters.composeFile }} pull ${{ parameters.serviceName }}
      docker compose -f ${{ parameters.composeFile }} up -d ${{ parameters.serviceName }}
    displayName: Deploy ${{ parameters.serviceName }}
```

An **extends template** (`extends:`) is stronger: it sets the allowed resources and schema for a pipeline. A pipeline that extends the template cannot step outside it:

```yaml
# azure-pipelines.yml
extends:
  template: templates/governed-cd.yml
  parameters:
    serviceName: inventory-api
```

The extends template can require a service connection, force a particular agent pool, block `script` steps, and restrict what variables may be set at queue time. The "Required template" check on a production environment verifies that the deploying pipeline extends the right template, enforcing the governance contract.

### 4.5 Template expressions vs runtime expressions

Azure Pipelines has three expression syntaxes:

| Syntax | Evaluated when | Use |
|---|---|---|
| `${{ expression }}` | YAML compile time, before the run starts | template parameters, `if` blocks in YAML |
| `$(variable)` | Macro expansion, at step start | task inputs, script arguments |
| `$[expression]` | Runtime expression, inside `condition` and `dependsOn` | conditions, `dependsOn`, `counter()` |

The confusion: `${{ variables.foo }}` works in template expressions only where YAML is expanded. `$(foo)` is substituted in strings but not in YAML keys or structure. Using the wrong syntax is a common cause of pipeline failures.

### 4.6 Redeploying a previous run

If production breaks after deployment, the fastest fix is often to redeploy the last known-good run. In Azure Pipelines, navigate to the run that produced the good artifact, open the Production stage and choose "Rerun failed jobs" or use the "Redeploy" button on the environment's deployment history. The redeploy re-runs the stage using that run's artifact, skipping the Build stage. Approvals and checks fire again, giving approvers a chance to review. The environment's deployment history shows the redeploy as a separate event. For a faster automated rollback, the `on.failure` hook in the deployment job can run a rollback script.

### Key terms

| Term | Definition |
|---|---|
| stage | A collection of jobs in a pipeline; can depend on other stages |
| deployment job | A job (`deployment:`) that records to an environment and supports strategies and lifecycle hooks |
| environment | A named set of resources in Azure DevOps with deployment history, approvals and checks |
| lifecycle hook | A named phase in a deployment strategy (`preDeploy`, `deploy`, `routeTraffic`, `postRouteTraffic`, `on.failure`, `on.success`) |
| extends template | A YAML template a pipeline must inherit, enforcing allowed resources and structure |
| pipeline artifact | An immutable file attachment to a pipeline run, downloadable by any downstream stage |
| branch control check | A check that blocks deployment unless the source branch matches a pattern |
| runOnce strategy | Deploys to all resources once; the simplest deployment strategy |

## 5. Architecture and working principles

```mermaid
%% C11-D08 Multi-stage Azure pipeline with environments and checks
flowchart TD
    PR["Pull request\n(branch build only)"]
    BUILD["Stage: Build\n- version from git tags\n- dotnet publish + container\n- publish pipeline artifact (digest)"]
    DEV["Stage: Dev\ndeployment job\nenvironment: brewbase-dev\nstrategy: runOnce\n- preDeploy: healthcheck old\n- deploy: compose pull + up\n- postRouteTraffic: smoke test\n- on.failure: rollback"]
    STAGING["Stage: Staging\ndependsOn: Dev\ncondition: succeeded + main branch\nenvironment: brewbase-staging\nCheck: manual approval (QA lead)\nCheck: branch = main"]
    PROD["Stage: Production\ndependsOn: Staging\nenvironment: brewbase-prod\nCheck: manual approval (ops lead)\nCheck: branch = main\nCheck: business hours Mon-Fri 09-17"]
    ARTIFACT[("Pipeline artifact\nimage digest + compose file")]

    PR -->|CI only| BUILD
    BUILD --> ARTIFACT
    ARTIFACT --> DEV
    DEV --> STAGING
    STAGING --> PROD
```

The build stage runs for every push. Dev deployment runs automatically after a successful build on any branch (useful for integration testing). Staging and production only deploy from `main` and require approvals. Each deployment stage downloads the same artifact the build stage produced, ensuring no second build can inject a difference.

## 6. Real-world engineering examples

**Artifact immutability prevents "it works on my machine".** A team builds the image in CI, publishes the digest `sha256:abc123` as a pipeline artifact, and each environment pulls exactly that digest. If a developer rebuilds the same tag locally and pushes it, the pipeline's deployed digest is unaffected. Drift in the running version is visible in the environment history.

**Governance without process overhead.** A financial services team replaces a manual change-management ticket with a required-template check and a manual approval on the production environment. The approval creates an audit trail with timestamps, approver names and the commit that was deployed. The pipeline is the change record.

**Branch-control check prevents hotfix theatre.** The staging environment's branch-control check requires `refs/heads/release/*` or `refs/heads/main`. A developer who tries to deploy directly from a feature branch receives "Branch 'refs/heads/feature/broken-fix' does not match the allowed pattern" before anything reaches staging, without needing a reviewer to remember to enforce the rule.

## 7. Technical demonstration

This example shows the CD pipeline's key sections. Full YAML is in `labs/LAB17_Promote_Inventory_Api_Through_Three_Environments/`.

**azure-pipelines-cd.yml (excerpts):**

```yaml
trigger:
  branches:
    include: ["main", "release/*"]

resources:
  pipelines:
    - pipeline: ci
      source: inventory-api-CI
      trigger: true

variables:
  - group: brewbase-common
  - name: imageName
    value: nexus.local:5000/brewbase/inventory-api

stages:
  # ── Build ───────────────────────────────────────────────────────────────────
  - stage: Build
    jobs:
      - job: Version
        steps:
          - checkout: self
            fetchDepth: 0
          - script: |
              VERSION=$(bash scripts/version.sh)
              echo "##vso[task.setvariable variable=Version;isOutput=true]$VERSION"
            name: setVersion
          - publish: $(System.DefaultWorkingDirectory)/digest.txt
            artifact: deployment-bundle

  # ── Dev ─────────────────────────────────────────────────────────────────────
  - stage: Dev
    dependsOn: Build
    variables:
      version: $[ stageDependencies.Build.Version.outputs['setVersion.Version'] ]
    jobs:
      - deployment: DeployDev
        environment: brewbase-dev.inventory-api-vm
        strategy:
          runOnce:
            preDeploy:
              steps:
                - script: bash scripts/healthcheck.sh http://localhost:8080/health old
                  displayName: Pre-deploy health check
            deploy:
              steps:
                - download: current
                  artifact: deployment-bundle
                - script: |
                    export IMAGE_TAG=$(version)
                    docker compose -f docker/compose.prod.yml pull inventory-api
                    docker compose -f docker/compose.prod.yml up -d inventory-api
                  displayName: Deploy inventory-api
            postRouteTraffic:
              steps:
                - script: bash scripts/healthcheck.sh http://localhost:8080/health new
                  displayName: Post-deploy smoke test
            on:
              failure:
                steps:
                  - script: |
                      PREV=$(cat $(Pipeline.Workspace)/deployment-bundle/prev-digest.txt)
                      IMAGE_TAG=$PREV docker compose -f docker/compose.prod.yml up -d inventory-api
                    displayName: Rollback to previous version

  # ── Staging ─────────────────────────────────────────────────────────────────
  - stage: Staging
    dependsOn: Dev
    condition: and(succeeded('Dev'), eq(variables['Build.SourceBranch'], 'refs/heads/main'))
    variables:
      version: $[ stageDependencies.Build.Version.outputs['setVersion.Version'] ]
    jobs:
      - deployment: DeployStaging
        environment: brewbase-staging.inventory-api-vm
        # Manual approval and branch control are configured on the environment in the portal
        strategy:
          runOnce:
            deploy:
              steps:
                - download: current
                  artifact: deployment-bundle
                - script: |
                    export IMAGE_TAG=$(version)
                    docker compose -f docker/compose.prod.yml up -d inventory-api
                  displayName: Deploy to staging

  # ── Production ──────────────────────────────────────────────────────────────
  - stage: Production
    dependsOn: Staging
    variables:
      version: $[ stageDependencies.Build.Version.outputs['setVersion.Version'] ]
    jobs:
      - deployment: DeployProd
        environment: brewbase-prod.inventory-api-vm
        strategy:
          runOnce:
            deploy:
              steps:
                - download: current
                  artifact: deployment-bundle
                - script: |
                    export IMAGE_TAG=$(version)
                    docker compose -f docker/compose.prod.yml up -d inventory-api
                  displayName: Deploy to production
```

**Expected output (Dev stage):**

```
##[section]Starting: Pre-deploy health check
old: HTTP 200 {"status":"ok"}
##[section]Starting: Deploy inventory-api
Pulling inventory-api ... done
Recreating inventory-api ... done
##[section]Starting: Post-deploy smoke test
new: HTTP 200 {"status":"ok","version":"1.4.3"}
```

**Registering a VM resource:**

```bash
# Run on the target Ubuntu 24.04 VM
mkdir -p /opt/azp && cd /opt/azp
curl -sL https://vstsagentpackage.azureedge.net/agent/4.x.x/vsts-agent-linux-x64-4.x.x.tar.gz | tar xz
./config.sh --environment --environmentname brewbase-dev \
            --acceptTeeEula --agent inventory-api-vm \
            --url https://dev.azure.com/<org> \
            --auth PAT --token <pat> \
            --work /opt/azp/_work
./svc.sh install && sudo ./svc.sh start
```

Expected output: `Service vstsagent.<org>.brewbase-dev.inventory-api-vm started.`

## 8. Hands-on lab

**C11-LAB17: Promote inventory-api through three environments**

Full instructions: `labs/LAB17_Promote_Inventory_Api_Through_Three_Environments/README.md`

**Overview.** You register three local Ubuntu 24.04 VMs (or Docker containers acting as VMs) as resources in `brewbase-dev`, `brewbase-staging` and `brewbase-prod` environments. You write the multi-stage CD pipeline, configure manual approvals and branch-control checks in the portal, trigger a release from `main`, approve the staging and production gates, and verify the deployment history in each environment. As a stretch goal, you force a failure in the postRouteTraffic step and verify that the `on.failure` rollback runs.

**Tier:** local-vm. **Cost:** Free (Azure DevOps free organisation; no Azure subscription).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Stage is skipped even though the upstream stage passed | `condition` uses `succeeded()` without naming the stage, which only checks the directly preceding stage | Name the stage: `succeeded('Dev')` or use `stageDependencies.Dev.result` |
| `$[ stageDependencies.X.Y.outputs['step.var'] ]` is empty | The job name or step name in the expression does not exactly match the YAML | Copy the job and step name from the YAML; names are case-sensitive |
| Deployment job fails with "environment not found" | The environment was not created before the first run, or the name in the YAML does not match the portal | Create the environment in the portal first, or let the first run create it, then add the resource |
| VM resource shows offline | The agent service on the VM stopped | SSH to the VM and run `sudo ./svc.sh status`; restart with `sudo ./svc.sh start` |
| Manual approval check is bypassed | The check is on the wrong environment (e.g. created a second environment with a typo in the name) | Check the environment name in the YAML matches exactly the environment with the approval configured |
| `on.failure` hook does not run | The pipeline uses a regular job, not a deployment job; `on.failure` is a deployment job lifecycle hook only | Convert the job to `deployment:` with a strategy |
| Template expression `${{ parameters.foo }}` is empty at runtime | Template parameters are compile-time only; they cannot reference runtime variables | Use `$(foo)` for runtime variable substitution; use `${{ parameters.foo }}` only for template parameters |
| Branch control check fails on a release from a service connection | The check compares `Build.SourceBranch` from the triggering pipeline; for pipeline resource triggers ensure the CD pipeline's own branch is set correctly | Add a condition at the stage level checking `resources.pipeline.ci.sourceBranch` |

## 10. Best practices

1. **Build once, deploy everywhere.** Publish the image digest as a pipeline artifact in the Build stage. Every subsequent stage downloads and uses the same digest. Never rebuild the image in a later stage.
2. **Put governance on the environment, not in the pipeline YAML.** Approvals and branch-control checks configured on an environment apply to every pipeline that targets it. A team cannot forget to add a gate.
3. **Use deployment jobs for every deployment.** Even if you do not need a strategy today, deployment jobs give you lifecycle hooks, environment history and rollback targeting for free.
4. **Name output variables exactly.** `outputs['stepName.varName']` is case-sensitive. Test the expression in a dry run before adding a condition that depends on it.
5. **Keep the extends template minimal.** An extends template that is too opinionated becomes a governance bottleneck. Lock the resources (agent pool, service connection) and leave the deployment steps to the pipeline.
6. **Test rollback.** Schedule a quarterly drill: break the postRouteTraffic step deliberately, verify the `on.failure` hook fires, and confirm the previous version is running.
7. **Separate CD pipelines from CI pipelines.** Use a `resources.pipelines` trigger so the CD pipeline starts when CI completes, keeping the two concerns in separate files.

## 11. Knowledge check

Answers are in `exercises/L17_answers.md`.

1. **(Multiple choice)** A stage has `condition: succeeded('Dev')`. The Dev stage is skipped because its own condition evaluated to false. What happens to this stage?
   a) It runs anyway  b) It is skipped  c) It fails  d) It waits for manual input

2. **(Conceptual)** Explain the difference between `${{ parameters.env }}`, `$(env)` and `$[variables.env]`. Give one context where each is correct.

3. **(Practical)** Write the YAML for a deployment job that targets `brewbase-prod.inventory-api-vm` with `runOnce`, a `deploy` hook that runs `deploy.sh`, and an `on.failure` hook that runs `rollback.sh`.

4. **(Scenario)** A developer pushes from `feature/new-auth` to trigger the CD pipeline. The Staging stage fails with "Branch does not match allowed pattern". What check caused this and where is it configured?

5. **(Conceptual)** What is the difference between `runOnce`, `rolling` and `canary` deployment strategies? When would you choose each?

6. **(Scenario)** The production deployment breaks. How do you redeploy the previous run's artifact without running a new build? List the UI steps and explain what fires again.

7. **(Practical)** Write an extends template that requires the pipeline to use the `brewbase-agents` pool and sets `REGISTRY` to `nexus.local:5000`, while allowing the pipeline to define its own `deploy` steps.

8. **(Conceptual)** The `on.failure` hook rolls back to `prev-digest.txt`. What must the deploy step do to ensure `prev-digest.txt` exists and contains the correct value before the deployment starts?

## 12. Practical assignment

**Scenario.** The Brewbase platform team needs automated promotion of `inventory-api` from dev to staging to production, with pipeline-enforced approvals and branch control.

**Requirements.** Complete **C11-LAB17** and in addition:

1. The CD pipeline has four stages (Build, Dev, Staging, Production) with correct `dependsOn` and conditions.
2. Dev deploys automatically from any branch; Staging and Production deploy only from `main`.
3. `brewbase-staging` has a manual approval (yourself as approver) and a branch-control check.
4. `brewbase-prod` has a manual approval, a branch-control check and a business-hours check (your local time, Mon-Fri 09:00-17:00).
5. Each deployment stage uses a deployment job with at minimum `preDeploy` and `deploy` hooks.
6. The same pipeline artifact (digest) is downloaded in Dev, Staging and Production; no second build runs.
7. Trigger a release from `main`, approve both gates, and show the deployment history in all three environments.
8. Force a failure in Dev's postRouteTraffic step, show the `on.failure` rollback running, and confirm the previous version is live.
9. `bash check.sh` prints PASS for every check.

Acceptance: portal screenshots showing deployment history in all three environments; evidence of the rollback run; check script passes. Hints: `exercises/L17_hints.md`. Reference solution: `exercises/L17_solution.md`.

## 13. Lesson summary

- Multi-stage pipelines use `dependsOn` and `condition` to sequence and gate stages; a skipped upstream causes downstream stages to be skipped unless they use `succeededOrFailed()`.
- Pipeline artifacts carry the image digest from Build to every downstream stage; no stage rebuilds the image.
- Deployment jobs (`deployment:`) record to an environment and support lifecycle hooks (`preDeploy`, `deploy`, `routeTraffic`, `postRouteTraffic`, `on.failure`, `on.success`) and three strategies: `runOnce`, `rolling`, `canary`.
- Environments hold VM resources registered by running a script on the target machine; approvals and checks (manual approval, branch control, business hours, required template) are configured on the environment and apply to every pipeline that targets it.
- Extends templates enforce allowed resources and structure; use them for governance without burdening each team.
- Template expressions (`${{}}`) expand at compile time; macro substitution (`$()`) expands at step start; runtime expressions (`$[]`) are evaluated in `condition` and `dependsOn`.
- To roll back, redeploy a previous run's artifact via the environment's deployment history; approvals fire again.

**Next:** C11-L18 covers variables, configuration and environment-based deployments in GitHub Actions.

## 14. Further learning

All optional.

- **Azure Pipelines environments documentation** (Microsoft): creating environments, VM resources, checks and approvals. https://learn.microsoft.com/en-us/azure/devops/pipelines/process/environments
- **Azure Pipelines deployment jobs** (Microsoft): strategies, lifecycle hooks, examples. https://learn.microsoft.com/en-us/azure/devops/pipelines/process/deployment-jobs
- **Azure Pipelines templates** (Microsoft): step, job, stage and extends templates with security and governance guidance. https://learn.microsoft.com/en-us/azure/devops/pipelines/process/templates
- **Azure Pipelines expressions** (Microsoft): template expressions, macro syntax and runtime expressions explained with examples. https://learn.microsoft.com/en-us/azure/devops/pipelines/process/expressions
