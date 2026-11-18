# C11-LAB09: Worker CI on Bitbucket with a self-hosted runner

**Tier:** saas-free. **Cost:** Free on Bitbucket Cloud Free plan (jobs on your local runner). **Time:** 45 to 60 minutes. **Automation:** manual.

## Objective

Mirror the Brewbase `worker` component to Bitbucket Cloud and build a `bitbucket-pipelines.yml` that runs `ruff`, `mypy` and `pytest` in parallel, builds the worker image and records a deployment to a test environment on `main`. Success: a pull-request pipeline fails on a planted type error, the main pipeline shows a deployment to test in the Deployments dashboard, and the build-minutes counter for the workspace does not increase.

## Environment and cost

- Bitbucket Cloud free organisation (account required).
- Ubuntu 24.04 host with Docker Engine (runs the local self-hosted runner).
- Bitbucket Pipelines runner binary (registered from workspace or repository settings).
- 50 monthly build minutes are not consumed when jobs use the self-hosted runner.

## Prerequisites

C11-L09 (the lesson), C11-LAB08 (GitLab runner setup), and a Bitbucket Cloud account.

## What you will build

```text
bitbucket-pipelines.yml
 ├── pull-requests: '**'
 │    ├── parallel:
 │    │    ├── step: ruff lint    (runs-on: self.hosted)
 │    │    └── step: mypy check   (runs-on: self.hosted)
 │    └── step: pytest            (runs-on: self.hosted)
 └── default:
      ├── parallel: (lint + mypy)
      ├── step: pytest
      ├── step: docker build
      └── step: record deployment (deployment: test)
```

## Steps

1. **Fork or mirror the Brewbase `worker` directory** to a new Bitbucket Cloud repository.
2. **Register a self-hosted runner** (Workspace Settings > Runners > Add runner). Follow the registration steps for a Linux Docker runner and note the runner's label.
3. **Write `bitbucket-pipelines.yml`** with `runs-on: self.hosted` on each step. Use a custom cache for the Python virtual environment.
4. **Push to a feature branch** and open a pull request. Confirm the parallel lint and mypy steps run simultaneously.
5. **Plant a type error** (add a wrong return type annotation to a function). Confirm the mypy step fails with a type error message.
6. **Revert the type error** and merge to main. Confirm: the main pipeline runs all steps, the Docker build step produces an image, and the deployment-to-test step appears in the Deployments dashboard.
7. **Check the workspace build-minutes counter** (Workspace Settings > Plan and billing): it must not have increased.

## Common mistakes

- Forgetting `runs-on: self.hosted` — jobs run on Atlassian infrastructure and consume build minutes.
- Using `|| true` on the pytest script line — pytest always exits 0 and planted failures are hidden.
- Not declaring `deployment: test` on the final step — no deployment record appears in the dashboard.

## Success criteria

- Pull-request pipeline triggers; a planted type error fails the mypy step with a clear error message.
- Parallel lint and mypy steps run at the same time (visible in the pipeline graph).
- The main pipeline shows a deployment record in the Deployments dashboard under "test".
- The build-minutes counter for the workspace does not increase (all jobs run on the self-hosted runner).
