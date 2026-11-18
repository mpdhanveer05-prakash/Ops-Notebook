---
id: C11-L09
course: C11
module: C11-M3
title: Bitbucket Pipelines for the Python worker
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C11-L02]
environment: saas-free
cost: "Free with own runner"
tools: ["Docker Engine with Compose v2", "A free Bitbucket Cloud account", "Python 3.12", "git"]
diagrams: []
labs: [C11-LAB09]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Bitbucket Pipelines for the Python worker

## 1. Lesson introduction

Bitbucket Pipelines is Atlassian's cloud-native CI/CD service, tightly integrated with Bitbucket Cloud repositories. It is the natural choice for teams already using Jira, Confluence and Bitbucket. The Brewbase Python worker—the service that consumes RabbitMQ messages and updates inventory—lives in a Bitbucket Cloud repository managed by the operations team, and the operations team wants its pipeline to match the same quality gates as the GitHub Actions workflows from earlier lessons.

This lesson writes a `bitbucket-pipelines.yml` for the Python worker: `default`, branch and pull-request pipelines, parallel steps, pip caching, Pipes for common tasks, and deployment environments. Because the Atlassian cloud free plan allows only 50 build minutes per month on Atlassian-hosted runners, the lab runs on a self-hosted Linux runner—a configuration that makes the free tier genuinely usable for real teams.

**The problem this lesson solves:** writing correct Bitbucket Pipelines YAML that uses parallel steps, caches and Pipes correctly, and running builds on a self-hosted runner to avoid burning the free plan's 50 monthly minutes.

## 2. Prerequisites

- [C11-L02 GitHub Actions fundamentals](L02_GitHub_Actions_Fundamentals.md): general CI/CD concepts—triggers, jobs, secrets, artifacts. This lesson focuses on how Bitbucket Pipelines implements those concepts differently.

**Self-check:**

1. In GitHub Actions, what is the difference between `on: push` and `on: pull_request`? (Push triggers on any push to a matching branch; pull_request triggers when a PR is opened, synchronized or reopened.)
2. What is a CI artifact, and why does it exist? (A file produced by one job and passed to another or made available after the pipeline finishes.)
3. What does `pip install -r requirements.txt` do? (Installs the packages listed in `requirements.txt` into the Python environment.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write a `bitbucket-pipelines.yml` with `default`, `branches`, `pull-requests` and `custom` pipelines, `steps`, `caches` and `artifacts`.
2. Run steps in parallel and use Pipes for common tasks with pinned versions.
3. Configure repository and deployment variables and Bitbucket deployment environments.
4. Run builds on a self-hosted Linux runner to stay within the free plan's build minutes.

## 4. Conceptual explanation

### 4.1 Bitbucket Cloud only

Bitbucket Server reached end-of-life on 15 February 2024. Bitbucket Data Center continues for self-managed deployments. This lesson covers **Bitbucket Cloud** only: the hosted service at bitbucket.org. Data Center has its own pipeline runner model and is not covered here.

### 4.2 Pipeline types

| Pipeline type | When it runs | YAML key |
|---|---|---|
| Default | Every push to any branch not matched by a `branches:` rule | `pipelines.default` |
| Branch | Pushes to a specific branch name or pattern | `pipelines.branches` |
| Pull request | When a PR is opened or updated | `pipelines.pull-requests` |
| Tag | When a Git tag is pushed | `pipelines.tags` |
| Custom | Triggered manually or by API | `pipelines.custom` |

### 4.3 Steps and parallel steps

A pipeline is a list of **steps**. Steps run sequentially by default. Wrapping multiple steps in a `parallel:` block runs them simultaneously:

```yaml
pipelines:
  default:
    - step:
        name: Install
        script:
          - pip install -r requirements.txt
    - parallel:
        - step:
            name: Lint
            script: [ruff check worker/]
        - step:
            name: Test
            script: [pytest tests/]
```

Parallel steps share no state: each runs in its own container. Files produced in one parallel step are not visible to the other unless they use shared artifacts (which are limited in Bitbucket: artifacts pass to the *next* step, not across parallel branches unless you use the `after-parallel:` key).

### 4.4 Caches vs artifacts

| Property | Cache | Artifact |
|---|---|---|
| Purpose | Speed up steps by reusing computed data | Pass files to the next step |
| Scope | Stored in Bitbucket's cache; keyed by pipeline ID | Per-step, consumed by later steps in the same pipeline |
| Built-in caches | `pip`, `maven`, `gradle`, `node`, `docker` | None; always explicit paths |
| Duration | Retained for 7 days | Until the step expires |

Built-in caches are defined with their name string; custom caches need a `custom-cache` definition at the top of the YAML.

### 4.5 Pipes

A **Pipe** is a reusable step published by Atlassian or the community. Pipes are Docker images that run a specific task—deploying to AWS, sending a Slack notification, uploading to an S3 bucket. You call them with `pipe: atlassian/PIPE-NAME:VERSION` and pass variables.

**Always pin Pipe versions.** Using `pipe: atlassian/slack-notify:2` means you get whatever version `2` resolves to, which can change. Pin to `2.1.0`:

```yaml
- pipe: atlassian/slack-notify:2.1.0
  variables:
    WEBHOOK_URL: $SLACK_WEBHOOK_URL
    MESSAGE: 'Deployment complete.'
```

### 4.6 Variables: repository, workspace and deployment

| Scope | Where to set it | Accessible in |
|---|---|---|
| Repository | Repository settings → Pipelines → Repository variables | All pipelines in this repository |
| Workspace | Workspace settings → Pipelines → Workspace variables | All repositories in the workspace |
| Deployment | Repository settings → Pipelines → Deployments → environment | Steps that specify `deployment: ENV_NAME` |

Variables can be **secured** (masked in logs, not visible after creation). Use secured variables for tokens, passwords and API keys. Secured variables cannot be read back after saving—save a copy in your secrets manager.

### 4.7 Self-hosted runners

The Bitbucket Cloud free plan includes **50 build minutes per month** on Atlassian-hosted runners. For teams building more than once a day, this runs out in days. The solution is a **self-hosted runner** (called a "runner" in Bitbucket; equivalent to a GitHub self-hosted runner). Self-hosted runners on Linux use Docker and are free: only the Atlassian-hosted minutes cost money.

A step uses a self-hosted runner by specifying `runs-on:`:

```yaml
- step:
    name: Test
    runs-on:
      - self.hosted
      - linux
    script:
      - pytest tests/
```

The labels `self.hosted` and `linux` match the labels you configure on the runner at registration time.

### Key terms

| Term | Definition |
|---|---|
| `bitbucket-pipelines.yml` | The pipeline definition file, committed at the repository root |
| Step | A unit of work; equivalent to a job in GitHub Actions |
| Parallel steps | Multiple steps that run simultaneously, each in its own container |
| Pipe | A reusable task distributed as a Docker image, called with `pipe:` |
| Deployment environment | A named target (test, staging, production) with its own variables and permissions |
| Secured variable | A masked variable whose value is hidden in logs and cannot be read back after creation |
| `runs-on:` | Labels that route a step to a matching self-hosted runner |
| Build minutes | The unit Bitbucket Cloud uses to measure usage on Atlassian-hosted runners (50/month free) |

## 5. Architecture and working principles

```mermaid
graph TD
    subgraph "Bitbucket Cloud"
        REPO[Git repository]
        PIPE_SVC[Pipelines service]
        DEP[Deployment environments\ntest / staging / production]
    end

    subgraph "Self-hosted runner (Linux Docker)"
        AGENT[Pipelines runner agent]
        subgraph "Per-step container"
            PY[python:3.12-alpine]
        end
    end

    PUSH[git push / PR] -->|triggers| PIPE_SVC
    PIPE_SVC -->|assigns step| AGENT
    AGENT -->|spawns| PY
    PY -->|pip install + pytest + ruff| RESULTS[Test results / artifacts]
    RESULTS -->|deployment step| DEP
```

**Cache flow:** On a cache hit, the Bitbucket cache service sends the cached `~/.cache/pip` to the runner before the step starts. On a miss, the step installs from PyPI and the runner uploads the new cache after the step.

## 6. Real-world engineering examples

**Case 1 — Free plan exhaustion:** A five-person team pushed to feature branches throughout the day and hit the 50 build-minute limit by day 8 of the month. The remaining 22 days had no CI. After setting up a self-hosted runner, only steps with `runs-on: [self.hosted, linux]` consumed Atlassian minutes (zero), and the free plan was never exhausted again.

**Case 2 — Unpinned Pipe breaking deployment:** A team used `pipe: atlassian/aws-ecs-deploy:1`. Atlassian published a breaking change in `1.5.0` that changed a required variable name. The deploy step started failing with an unhelpful error. After pinning to `1.4.2` and updating gradually, the team added a policy: all Pipes must be pinned to a patch version.

**Case 3 — Deployment environment permission:** The production deployment step ran on every pull request. A junior developer merged a PR late Friday and the broken code deployed to production. After configuring the `production` deployment environment with a manual approval gate, deployments to production required an explicit click in the Bitbucket UI.

**Case 4 — Parallel step artifact limitation:** A team tried to pass a file from a `lint` parallel step to a `test` parallel step (both in the same `parallel:` block). The file was not available. Bitbucket artifacts only flow to steps *after* the parallel block, not within it. The team restructured: a `prepare` step ran first, then the parallel block used the cache.

## 7. Technical demonstration

### 7.1 Minimal bitbucket-pipelines.yml

```yaml
# bitbucket-pipelines.yml
image: python:3.12-alpine

pipelines:
  default:
    - step:
        name: Install and test
        caches:
          - pip
        script:
          - pip install -r requirements.txt
          - pytest tests/ -v
```

### 7.2 Default pipeline with parallel lint and test

```yaml
image: python:3.12-alpine

pipelines:
  default:
    - step:
        name: Install
        caches:
          - pip
        script:
          - pip install -r requirements.txt -r requirements-dev.txt
        artifacts:
          - .venv/**
    - parallel:
        - step:
            name: Lint
            caches:
              - pip
            script:
              - pip install ruff
              - ruff check worker/ tests/
        - step:
            name: Unit tests
            caches:
              - pip
            script:
              - pip install -r requirements.txt -r requirements-dev.txt
              - pytest tests/unit/ -v --junitxml=test-results.xml
            artifacts:
              - test-results.xml
```

### 7.3 Branch and pull-request pipelines

```yaml
  branches:
    main:
      - step:
          name: Integration test
          caches: [pip]
          services: [postgres, rabbitmq]
          script:
            - pip install -r requirements.txt -r requirements-dev.txt
            - pytest tests/integration/ -v
      - step:
          name: Deploy to staging
          deployment: staging
          script:
            - echo "Deploy worker image to staging"

  pull-requests:
    '**':
      - step:
          name: PR quality gate
          caches: [pip]
          script:
            - pip install -r requirements.txt -r requirements-dev.txt
            - ruff check worker/ tests/
            - pytest tests/unit/ -v --junitxml=test-results.xml
          artifacts:
            - test-results.xml

definitions:
  services:
    postgres:
      image: postgres:17-alpine
      environment:
        POSTGRES_PASSWORD: testpass
        POSTGRES_DB: brewbase_test
    rabbitmq:
      image: rabbitmq:4-alpine
```

### 7.4 Using a Pipe with a pinned version

```yaml
      - step:
          name: Notify Slack on failure
          script:
            - echo "Build status check"
          after-script:
            - |
              if [ $BITBUCKET_EXIT_CODE -ne 0 ]; then
                pipe: atlassian/slack-notify:2.1.0
                variables:
                  WEBHOOK_URL: $SLACK_WEBHOOK_URL
                  MESSAGE: "Worker pipeline failed on $BITBUCKET_BRANCH"
              fi
```

### 7.5 Running on a self-hosted runner

```yaml
      - step:
          name: Integration test (self-hosted)
          runs-on:
            - self.hosted
            - linux
          caches: [pip]
          script:
            - pip install -r requirements.txt -r requirements-dev.txt
            - pytest tests/integration/ -v
```

**Registering the self-hosted runner:**

```bash
# Download the runner agent
curl -LO https://product-downloads.atlassian.com/software/bitbucket/pipelines/atlassian-bitbucket-pipelines-runner-latest.tar.gz
tar xzf atlassian-bitbucket-pipelines-runner-latest.tar.gz
cd atlassian-bitbucket-pipelines-runner

# Register (token from Workspace settings → Pipelines → Runners → Add runner)
./start.sh \
  --workspace MY_WORKSPACE \
  --repository MY_REPO \
  --token RUNNER_TOKEN \
  --name brewbase-worker-runner \
  --labels self.hosted,linux
# Expected: Runner started. Waiting for jobs...
```

## 8. Hands-on lab

**Lab C11-LAB09 — Worker CI on Bitbucket with a self-hosted runner**

Tier: saas-free | Cost: Free with own runner

In this lab you:

1. Fork the Brewbase Python worker repository to your Bitbucket Cloud account.
2. Register a self-hosted Linux runner on your machine.
3. Write the `bitbucket-pipelines.yml` with `default`, `pull-requests` and `branches.main` pipelines.
4. Add a `deployment: test` environment and configure a repository variable for the worker's RabbitMQ connection string.
5. Open a pull request and confirm the PR quality gate runs on the self-hosted runner.
6. Merge to `main` and confirm the integration test and staging deployment steps run.

See [`../labs/LAB09_Worker_CI_On_Bitbucket_With_A_Self_Hosted_Runner/README.md`](../labs/LAB09_Worker_CI_On_Bitbucket_With_A_Self_Hosted_Runner/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Free plan minutes exhausted in week 1 | All steps use Atlassian-hosted runners | Add `runs-on: [self.hosted, linux]` to all steps |
| Artifact not available in next step | Artifact path is wrong or file was not created | Print `ls -la` at the end of the step; check the `artifacts:` path matches |
| Parallel step cannot see previous step's output | Tried to share via artifact within a `parallel:` block | Artifacts flow to steps *after* the parallel block; restructure if needed |
| Pipe fails with unexpected variable error | Pipe version updated with breaking change | Pin the pipe to an exact patch version (e.g., `2.1.0`) |
| Secured variable appears as `***` in logs | Bitbucket masks it correctly | This is expected behaviour; use `echo` only for debugging non-secured values |
| Step runs on Atlassian runners despite `runs-on:` | Runner is offline or labels do not match | Check runner status in Workspace settings; confirm labels match exactly |
| `services:` container not healthy when tests run | Health check not configured; test starts too early | Add a `sleep 10` as a workaround, or use `wait-for-it.sh` for a proper check |
| `deployment:` step runs on every PR | The `branches:` or `pull-requests:` scope is too broad | Move deployment steps under `branches.main` only |

## 10. Best practices

1. **Use self-hosted runners for all substantive work.** The 50 monthly free minutes vanish fast. Treat Atlassian-hosted minutes as a fallback, not the default.
2. **Pin Pipe versions to a patch version** (e.g., `2.1.0` not `2`). An unpinned Pipe is an unreviewed upstream dependency update.
3. **Use deployment environments** for staging and production steps. They show deployment history in the Bitbucket UI and support manual approval gates.
4. **Mark all sensitive variables as secured.** An unsecured variable can be echoed in a `script:` and exposed in logs.
5. **Cache per requirements file.** Use a custom cache definition keyed by `requirements.txt` hash if possible; at minimum use the built-in `pip` cache.
6. **Fail fast: put lint and type-check in a step before parallel tests.** A syntax error should not start 3 parallel test steps.
7. **Use `services:` for database and queue dependencies** rather than starting them in `script:`. Services start before the step and are networked automatically.
8. **Separate PR pipelines from default/branch pipelines** so PR gates are fast (unit + lint only) and main branch builds are thorough (integration + deploy).

## 11. Knowledge check

1. A team has a Bitbucket Cloud free plan. They push 20 times a day. Each build takes 5 minutes on an Atlassian-hosted runner. How many days before the free plan runs out?

2. What is the difference between a Bitbucket cache and a Bitbucket artifact? Give one example use case for each.

3. A `parallel:` block has a `lint` step and a `test` step. The `lint` step produces a file called `lint-report.txt`. Can the `test` step read `lint-report.txt`? Why or why not?

4. What is a Pipe? Why should you pin Pipe versions?

5. A developer adds a repository variable called `DATABASE_URL`. Should it be secured? What does "secured" mean in Bitbucket Pipelines?

6. A step has `deployment: production`. What does this do in the Bitbucket UI?

7. A self-hosted runner is registered but steps assigned to it stay `Pending`. What are three things you would check?

8. Write the `bitbucket-pipelines.yml` snippet that runs `pytest tests/` only when a pull request is opened or updated against any branch, using a self-hosted runner.

## 12. Practical assignment

The Brewbase Python worker has these quality gates: `ruff` linting, `mypy` type checking, `pytest` unit tests, and an integration test that requires PostgreSQL and RabbitMQ.

1. Write a `bitbucket-pipelines.yml` that:
   - On pull requests: runs lint (`ruff`), type check (`mypy`) and unit tests in parallel, all on a self-hosted runner.
   - On pushes to `main`: runs lint, type check, unit tests (all in parallel), then integration tests (sequential, using `services: [postgres, rabbitmq]`), then deploys to the `test` deployment environment.
   - Uses the built-in `pip` cache on every step.
2. Add a repository variable `RABBITMQ_URL` (secured) and use it in the integration test step.
3. Register a self-hosted runner, run the PR pipeline locally, and confirm all three parallel steps succeed.
4. Introduce a `ruff` lint error. Confirm the lint step fails and the integration test step does not start.

## 13. Lesson summary

Bitbucket Pipelines uses a YAML model similar to GitHub Actions but with its own vocabulary. `default` pipelines run on every push; `branches` and `pull-requests` pipelines add targeted triggers. Steps are the unit of work; `parallel:` runs steps simultaneously; artifacts pass output to later steps (not to other parallel steps in the same block).

Pipes are reusable tasks published as Docker images. Pinning them to a patch version prevents silent breaking changes.

The 50 free monthly minutes are only enough for a solo developer who pushes once a day. Self-hosted runners (registered via the workspace settings UI) are the right answer for any real team, and they are free.

Deployment environments link pipeline steps to named targets, show deployment history in the UI, and support manual approval gates for production.

## 14. Further learning

- [Bitbucket Pipelines documentation](https://support.atlassian.com/bitbucket-cloud/docs/get-started-with-bitbucket-pipelines/): Reference for all YAML keys.
- [Bitbucket Pipelines YAML reference](https://support.atlassian.com/bitbucket-cloud/docs/bitbucket-pipelines-configuration-reference/): Complete keyword reference.
- [Self-hosted runners](https://support.atlassian.com/bitbucket-cloud/docs/runners/): Registration and configuration.
- [Atlassian Pipes catalog](https://bitbucket.org/atlassian/workspace/projects/BPT): Browsable list of official Pipes.
- [Bitbucket Deployments](https://support.atlassian.com/bitbucket-cloud/docs/set-up-and-monitor-deployments/): Environments, manual gates and deployment history.
- [Bitbucket Cloud pricing](https://www.atlassian.com/software/bitbucket/pricing): Free plan limits, build minute packages.
