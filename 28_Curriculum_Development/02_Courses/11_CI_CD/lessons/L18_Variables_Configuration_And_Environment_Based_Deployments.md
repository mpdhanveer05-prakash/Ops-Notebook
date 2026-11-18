---
id: C11-L18
course: C11
module: C11-M4
title: Variables, configuration and environment-based deployments
level: intermediate
type: hands-on
estimated_minutes: 180
prerequisites: [C11-L02, C11-L19]
environment: local-vm
cost: "Free (public GitHub repository; an ephemeral self-hosted runner in a local VM deploys to three local Compose environments)."
tools: ["GitHub Actions", "GitHub Environments", "Docker Compose", "Ubuntu 24.04 VM (self-hosted runner)", "git, bash"]
diagrams: []
labs: [C11-LAB18]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Variables, configuration and environment-based deployments

## 1. Lesson introduction

The `orders-api` image builds cleanly in CI, but every time the team promotes it to staging the wrong database URL is used, and the connection string for the payment gateway is embedded in the Docker Compose file. When the team tries to fix it by adding the string as a repository secret, the production deployment accidentally picks up the staging value.

These are configuration discipline problems: the team has not separated what changes between environments from what the image provides, has not thought about where each value lives, and has not enforced which branches are allowed to deploy to which environment. This lesson solves all three.

**The problem this lesson solves:** knowing where configuration and secrets belong at each scope, promoting a single image digest through three environments safely, and using GitHub environments to enforce deployment rules.

## 2. Prerequisites

- C11-L02: GitHub Actions workflow syntax, jobs, steps, secrets and contexts.
- C11-L19: pipeline secrets classification, masking and storage per CI tool. L18 builds on the concepts from L19 (specifically GitHub secrets and their scopes); check L19 first if you have not read it.
- Basic Docker Compose: `image:`, `environment:`, `.env` files.
- Twelve-factor app methodology concepts are introduced here; no prior reading required.

**Self-check:**

1. What is the GitHub Actions `env` context? (`env` holds environment variables set in the workflow, job or step scope; `secrets` holds encrypted values from repository or environment secrets.)
2. Why is a repository secret not the right place for a production database URL? (Repository secrets are accessible to any workflow and any environment that runs from that repository; they cannot be scoped to production only.)
3. What does image promotion by digest mean? (Pulling or deploying by `image@sha256:...` guarantees exactly the bytes that passed CI, regardless of what tag currently points to in the registry.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Separate configuration from artifacts and choose where each environment's values live (image, file, variable, secret, config service).
2. Explain variable scopes and precedence across GitHub Actions, GitLab, Jenkins and Azure Pipelines.
3. Implement GitHub environments with protection rules, environment variables and secrets, and deployment branch and tag policies.
4. Promote one image digest from dev to staging to production with approvals, using an ephemeral self-hosted runner safely.

## 4. Conceptual explanation

### 4.1 Twelve-factor configuration

Factor III of the twelve-factor app: store configuration in the environment, not in the code. "Configuration" is anything that varies between deploys: service URLs, credentials, feature-flag addresses, replica counts. The image must be identical across environments; only the environment into which it is placed changes.

**Where configuration lives:**

| Tier | What goes here | Examples |
|---|---|---|
| Baked into the image | Structural defaults, paths, port numbers | `PORT=8080`, `LOG_FORMAT=json` |
| Config file (versioned) | Non-secret, environment-specific structure | `config/prod.yaml`, `nginx.conf` |
| CI/CD variable | Non-secret, environment-specific values | `REPLICA_COUNT`, `LOG_LEVEL` |
| CI/CD secret | Sensitive values, scoped to environment | DB passwords, API keys |
| Config service | Dynamic, runtime-readable config | feature flags (OpenFeature/flagd, L20), Consul |

A common mistake: putting secrets in config files, then committing those files. Another: putting all values in the image so the same image cannot be used in staging and production. The rule of thumb: if the value would change between a deploy to staging and a deploy to production, it does not belong in the image.

### 4.2 Variable scopes and precedence

Every CI tool has multiple scopes. A value at a narrower scope wins over a wider one for the same name.

**GitHub Actions precedence (narrowest wins):**

```
step env > job env > workflow env > environment secret/variable > repository secret/variable > organisation secret/variable
```

| Scope | Set via | Accessible to |
|---|---|---|
| Organisation | Org Settings > Secrets/Variables | All repositories (with policy) |
| Repository | Repo Settings > Secrets/Variables | All workflows in the repo |
| Environment | Repo Settings > Environments > Secrets/Variables | Workflows that target that environment |
| Workflow `env:` | YAML | That workflow |
| Job `env:` | YAML | That job |
| Step `env:` | YAML | That step |

**GitLab CI precedence (narrowest wins):**

```
job variable > trigger variable > pipeline schedule variable > group/project variable > .gitlab-ci.yml variable
```

Protected variables (available only on protected branches/tags) and masked variables (redacted in logs) are orthogonal to scope; a variable can be both.

**Jenkins precedence:** environment variables set with `withEnv` or `env.X = Y` override what the agent provides; credentials bound with `withCredentials` are available only inside the block. There is no built-in concept of "environments" in Jenkins; teams commonly use a folder or a parameter.

**Azure Pipelines precedence (narrowest wins):**

```
step level variable > job level variable > stage level variable > pipeline level variable > variable group > queue-time variable
```

Secret variables (marked secret) are masked in logs and not passed to child processes unless explicitly mapped. Environment-scoped variables do not exist natively in YAML pipelines; teams use variable groups linked to Key Vault or deployment job outputs.

### 4.3 GitHub environments: protection rules, variables and secrets

A GitHub environment is a named deployment target defined in the repository's Settings > Environments. Each environment can have:

- **Required reviewers:** named users or teams who must approve before the job starts.
- **Wait timer:** a delay (1-30 days) before the job can start, allowing cancellation.
- **Deployment branch and tag policies:** restrict which branches or tags may deploy to this environment. Options: "All branches", "Protected branches only", or specific branch name patterns (e.g. `main`, `release/*`).
- **Environment secrets:** encrypted values available only to jobs targeting this environment.
- **Environment variables:** plain-text values available only to jobs targeting this environment.

**Plan limits (as of 2026-11-18):** Environment protection rules (required reviewers, wait timers, branch policies) are available on GitHub Free for public repositories, and on GitHub Team and GitHub Enterprise for private repositories. Free plan private repositories can create environments with variables and secrets but cannot add protection rules.

**Using an environment in a workflow:**

```yaml
jobs:
  deploy-staging:
    runs-on: ubuntu-latest
    environment:
      name: staging
      url: https://staging.brewbase.internal
    steps:
      - run: echo "DB_URL is ${{ vars.DB_URL }}"
      - run: deploy.sh
        env:
          DB_PASSWORD: ${{ secrets.DB_PASSWORD }}
```

The job's `environment:` field names the environment. `vars.DB_URL` reads an environment variable; `secrets.DB_PASSWORD` reads an environment secret. These are not visible to jobs targeting a different environment or to jobs with no `environment:` field.

### 4.4 Promotion by digest

A container image tag is mutable: `nexus.local:5000/brewbase/orders-api:1.4.3` can be overwritten. A digest (`sha256:abc123...`) is content-addressed and immutable. Promoting by digest guarantees that staging and production receive exactly the bytes that passed CI, even if someone pushes a new image to the same tag.

**Workflow:**

1. CI builds the image, pushes it to the registry with a tag and captures the digest.
2. CI writes the digest to a job output or artifact.
3. Each deployment job reads the digest and pulls by digest: `image@sha256:abc123`.

```yaml
jobs:
  build:
    outputs:
      digest: ${{ steps.push.outputs.digest }}
    steps:
      - uses: docker/build-push-action@v6
        id: push
        with:
          push: true
          tags: nexus.local:5000/brewbase/orders-api:${{ env.VERSION }}

  deploy-dev:
    needs: build
    environment: dev
    steps:
      - run: |
          IMAGE="nexus.local:5000/brewbase/orders-api@${{ needs.build.outputs.digest }}"
          IMAGE=$IMAGE docker compose -f docker/compose.prod.yml up -d orders-api
```

### 4.5 Self-hosted runners: ephemeral mode and fork safety

A **self-hosted runner** runs workflow jobs on a machine you control. Risks and mitigations:

| Risk | Mitigation |
|---|---|
| A job leaves state (files, processes, credentials) that a later job reads | Run in **ephemeral** mode: `--ephemeral` flag; the runner exits after one job and the daemon spawns a fresh instance |
| A fork pull request triggers a workflow that accesses repository secrets | Secrets are **not** passed to workflows triggered by fork PRs on public repositories; never grant `pull_request` trigger workflows access to secrets |
| A malicious workflow modifies the runner's environment | Ephemeral mode; run the runner as a low-privilege user; use a dedicated VM per repository |

Ephemeral runners are started via the GitHub Actions runner application: the runner registers, runs one job and de-registers. The runner daemon (JIT runner via REST API or the classic `--ephemeral` flag) starts a new process for the next job. For the lab, a systemd service wraps the runner loop:

```bash
# /etc/systemd/system/actions-runner.service (excerpt)
ExecStart=/opt/actions-runner/run.sh --ephemeral
Restart=always
```

### 4.6 Preview environments per pull request

A **preview environment** (also called a review environment or ephemeral environment) is an isolated deployment created for each pull request. The workflow deploys the PR's image to a unique URL and tears it down when the PR closes. This gives reviewers a live version without promoting to staging.

Concepts: use `github.event.pull_request.number` as a suffix to namespace the deployment; store the URL as a deployment status; use `workflow_run` or `pull_request_target` with care on public repositories. Full implementation is out of scope for this lesson (C11-L23 addresses it in the context of canary deployments).

### Key terms

| Term | Definition |
|---|---|
| twelve-factor config | App configuration stored in the environment, not in the code or image |
| environment variable (GitHub) | A plain-text value scoped to a named GitHub environment |
| environment secret (GitHub) | An encrypted value scoped to a named GitHub environment |
| deployment branch policy | A GitHub environment rule that restricts which branches or tags may deploy |
| promotion by digest | Deploying a container by its content-addressed digest rather than a mutable tag |
| ephemeral runner | A self-hosted runner that registers, runs one job and exits, leaving no state |
| preview environment | An ephemeral deployment created per pull request for review purposes |

## 5. Architecture and working principles

```mermaid
%% C11-D09 Promoting one artifact through environments
flowchart TD
    CI["CI workflow\n(push to main)\nbuild + push image\ncapture digest"]
    DEV_JOB["Job: deploy-dev\nenvironment: dev\n(no protection)\nvars.DB_URL = dev-db.internal\nsecrets.DB_PASSWORD = devpw"]
    STAGING_JOB["Job: deploy-staging\nenvironment: staging\nRequired reviewer: QA lead\nBranch policy: main\nvars.DB_URL = staging-db.internal\nsecrets.DB_PASSWORD = stagingpw"]
    PROD_JOB["Job: deploy-production\nenvironment: production\nRequired reviewer: ops lead\nWait timer: 5 min\nBranch policy: main\nvars.DB_URL = prod-db.internal\nsecrets.DB_PASSWORD = prodpw"]
    DIGEST[("digest: sha256:abc123")]
    RUNNER["Ephemeral self-hosted runner\n(Ubuntu 24.04 VM)\nRuns all three deploy jobs"]

    CI --> DIGEST
    DIGEST --> DEV_JOB
    DEV_JOB --> STAGING_JOB
    STAGING_JOB --> PROD_JOB
    DEV_JOB --> RUNNER
    STAGING_JOB --> RUNNER
    PROD_JOB --> RUNNER
```

Each deployment job runs on the same ephemeral runner VM but receives configuration from its named environment only. The same digest flows through all three jobs.

## 6. Real-world engineering examples

**Configuration drift caught by scoped variables.** A team used repository-level variables for all three environments. When they updated `DB_URL` for production, staging still used the old value. After moving to environment-scoped variables, each environment's value is independent and the drift became impossible.

**Fork PR safety.** A public open-source project uses required reviewers on the `staging` environment and a branch policy of `main`. A malicious fork PR cannot trigger a deployment: the workflow's `environment: staging` requires a reviewer's approval, and the branch-policy check blocks any branch other than `main` from accessing the environment.

**Digest promotion in regulated industry.** A healthcare SaaS provider promotes images by digest and stores the digest in an audit log for each environment. When auditors ask "what exact bytes were running in production on this date?", the answer comes from the deployment history with one lookup.

## 7. Technical demonstration

**Repository structure:**

```
.github/
  workflows/
    deploy.yml
config/
  dev/
    app.env          # non-secret config committed to repo
  staging/
    app.env
  production/
    app.env
docker/
  compose.prod.yml
```

**deploy.yml:**

```yaml
name: Deploy orders-api
on:
  workflow_run:
    workflows: ["CI"]
    types: [completed]
    branches: [main]

jobs:
  build:
    if: ${{ github.event.workflow_run.conclusion == 'success' }}
    runs-on: ubuntu-latest
    outputs:
      digest: ${{ steps.push.outputs.digest }}
      version: ${{ steps.version.outputs.version }}
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
      - id: version
        run: echo "version=$(bash scripts/version.sh)" >> "$GITHUB_OUTPUT"
      - uses: docker/build-push-action@v6
        id: push
        with:
          push: true
          tags: nexus.local:5000/brewbase/orders-api:${{ steps.version.outputs.version }}

  deploy-dev:
    needs: build
    runs-on: [self-hosted, brewbase]
    environment:
      name: dev
      url: http://dev.brewbase.internal:3000
    steps:
      - uses: actions/checkout@v4
      - name: Deploy
        env:
          IMAGE: nexus.local:5000/brewbase/orders-api@${{ needs.build.outputs.digest }}
          DB_URL: ${{ vars.DB_URL }}
          DB_PASSWORD: ${{ secrets.DB_PASSWORD }}
        run: |
          cp config/dev/app.env .env
          echo "DB_URL=$DB_URL" >> .env
          echo "DB_PASSWORD=$DB_PASSWORD" >> .env
          IMAGE=$IMAGE docker compose -f docker/compose.prod.yml up -d orders-api

  deploy-staging:
    needs: [build, deploy-dev]
    runs-on: [self-hosted, brewbase]
    environment:
      name: staging
      url: http://staging.brewbase.internal:3000
    steps:
      - uses: actions/checkout@v4
      - name: Deploy
        env:
          IMAGE: nexus.local:5000/brewbase/orders-api@${{ needs.build.outputs.digest }}
          DB_URL: ${{ vars.DB_URL }}
          DB_PASSWORD: ${{ secrets.DB_PASSWORD }}
        run: |
          cp config/staging/app.env .env
          echo "DB_URL=$DB_URL" >> .env
          echo "DB_PASSWORD=$DB_PASSWORD" >> .env
          IMAGE=$IMAGE docker compose -f docker/compose.prod.yml up -d orders-api

  deploy-production:
    needs: [build, deploy-staging]
    runs-on: [self-hosted, brewbase]
    environment:
      name: production
      url: http://prod.brewbase.internal:3000
    steps:
      - uses: actions/checkout@v4
      - name: Deploy
        env:
          IMAGE: nexus.local:5000/brewbase/orders-api@${{ needs.build.outputs.digest }}
          DB_URL: ${{ vars.DB_URL }}
          DB_PASSWORD: ${{ secrets.DB_PASSWORD }}
        run: |
          cp config/production/app.env .env
          echo "DB_URL=$DB_URL" >> .env
          echo "DB_PASSWORD=$DB_PASSWORD" >> .env
          IMAGE=$IMAGE docker compose -f docker/compose.prod.yml up -d orders-api
```

**Registering an ephemeral self-hosted runner:**

```bash
mkdir -p /opt/actions-runner && cd /opt/actions-runner
# Download the runner (replace VERSION with the latest from github.com/actions/runner/releases)
curl -sLO https://github.com/actions/runner/releases/download/v2.x.x/actions-runner-linux-x64-2.x.x.tar.gz
tar xzf actions-runner-linux-x64-2.x.x.tar.gz
# Register (use a fine-grained PAT with repo write:actions scope)
./config.sh --url https://github.com/<org>/brewbase --token <RUNNER_TOKEN> \
            --labels brewbase --ephemeral
# Install as a service
sudo ./svc.sh install runner-user
sudo ./svc.sh start
```

Expected output: `Runner registered: actions-runner-linux-x64 / brewbase`

**Verifying digest promotion:**

```bash
# In the deploy step, print what is running
docker inspect orders-api --format '{{.Image}}'
# Expected: sha256:abc123def456...
```

## 8. Hands-on lab

**C11-LAB18: dev, staging and production for orders-api**

Full instructions: `labs/LAB18_Dev_Staging_And_Production_For_Orders_Api/README.md`

**Overview.** You create three GitHub environments (`dev`, `staging`, `production`) with scoped variables and secrets and protection rules (required reviewer and branch policy on staging and production). You register an ephemeral self-hosted runner on a local Ubuntu 24.04 VM. You write the multi-job deployment workflow that promotes the same digest through all three environments, approve the staging and production gates, and verify that each environment receives its own configuration values. As a stretch goal, trigger the workflow from a feature branch and observe that the branch policy blocks deployment to staging.

**Tier:** local-vm. **Cost:** Free (public GitHub repository).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `vars.DB_URL` is empty in the job | The variable was set at repository scope, not environment scope, and the job's `environment:` name does not match | Check Settings > Environments, confirm the environment name matches the YAML exactly |
| Secrets are not passed to the workflow triggered by a fork PR | Expected behaviour: GitHub does not pass secrets to fork PRs on public repositories | Use required reviewers on the environment to gate deployment; never attach secrets to `pull_request` triggered jobs |
| Self-hosted runner is not picked up | The runner is not registered with the same labels as `runs-on` | Re-register the runner with matching labels; check the runner's status in Settings > Actions > Runners |
| Digest output is empty from `docker/build-push-action` | The `push: true` flag is missing, or the action version does not support `digest` output | Add `push: true`; use `docker/build-push-action@v6` or later |
| Production job runs even though staging failed | `needs: [build, deploy-staging]` defaults to requiring both to succeed; a custom `if` condition overrides this | Remove any `if: always()` from the production job; `needs` already enforces success by default |
| Environment variables from the step `env:` are logged | A `run:` step printed the value with `echo` | Remove debug echoes; set `DB_PASSWORD` only in env, never echo it; check for `set -x` in scripts |
| Deployment URL does not appear in the PR | `url:` is set on the environment but `workflow_run` does not create a deployment for the PR | Use `pull_request` trigger for preview environments; `workflow_run` creates a deployment for the commit, not the PR |

## 10. Best practices

1. **Never put secrets in config files committed to the repository.** Use environment secrets for sensitive values, committed config files for non-secret structure.
2. **Scope secrets to the narrowest environment.** A staging API key should not be a repository secret; it should be an environment secret on `staging` only.
3. **Use `vars` for non-secret environment-specific values.** `vars.DB_URL` is visible in logs and in the environment settings, which makes debugging easier; `secrets.DB_PASSWORD` is masked.
4. **Promote by digest, not by tag.** Tags are mutable; digests are not. Write the digest to a job output and use it in every downstream deployment job.
5. **Run self-hosted runners as ephemeral.** Non-ephemeral runners accumulate state between jobs, which can cause data leaks, credential persistence and test interference.
6. **Never use self-hosted runners for untrusted fork PRs on public repositories.** Even with no secrets, a malicious workflow can abuse runner resources and affect other jobs.
7. **Test branch policies.** Create a test branch, trigger the workflow, and confirm the deployment is blocked at the environment check before merging the protection rule.

## 11. Knowledge check

Answers are in `exercises/L18_answers.md`.

1. **(Multiple choice)** A GitHub environment secret and a repository secret have the same name. A job targets the environment. Which value does the job receive?
   a) Repository secret  b) Environment secret  c) An error  d) The last one set

2. **(Conceptual)** Explain why `DB_PASSWORD` should be an environment secret on `production` rather than a repository secret. What risk does the repository secret create?

3. **(Practical)** Write the GitHub Actions YAML for a `deploy-production` job that requires the `deploy-staging` job to succeed, targets the `production` environment, and uses a digest from the `build` job's output.

4. **(Scenario)** A developer adds `echo $DB_PASSWORD` to the deploy script. What happens to the secret in the logs, and what is a masked-secret caveat to be aware of?

5. **(Conceptual)** Describe the variable precedence in GitHub Actions from widest to narrowest scope. If `LOG_LEVEL=warn` is set at repository scope and `LOG_LEVEL=debug` is set as an environment variable on `dev`, which value does a job targeting `dev` receive?

6. **(Scenario)** A workflow that promotes by digest is triggered twice within a minute. The second trigger's build produces a different digest because a dependency was updated. What does staging receive, and how would you prevent this?

7. **(Practical)** Write the systemd service snippet that wraps an ephemeral GitHub Actions runner so it restarts automatically after each job.

8. **(Conceptual)** What plan level is required to add required reviewers and branch policies to a GitHub environment on a private repository? What is available on the GitHub Free plan for private repositories?

## 12. Practical assignment

**Scenario.** The Brewbase platform team wants `orders-api` promoted through dev, staging and production with environment-scoped configuration, approval gates and an ephemeral runner.

**Requirements.** Complete **C11-LAB18** and in addition:

1. The `dev`, `staging` and `production` GitHub environments each have distinct `DB_URL` variables and `DB_PASSWORD` secrets.
2. Staging has a required reviewer (yourself) and a branch policy of `main` only.
3. Production has a required reviewer and a wait timer of at least 5 minutes.
4. The deploy workflow promotes by digest; the same digest value is printed in all three deployment steps.
5. The ephemeral runner runs as a non-root user and restarts automatically between jobs.
6. Trigger a release from `main`, approve the gates and show the deployment URL in the GitHub environments page.
7. Trigger the workflow from a branch other than `main`; show the staging deployment is blocked by the branch policy.
8. Add `echo "password=$DB_PASSWORD"` to the staging deploy step, run it, and show what appears in the log. Remove the echo.
9. `bash check.sh` prints PASS for every check.

Acceptance: screenshots of environment configuration, deployment history and blocked branch attempt; evidence of digest consistency; check script passes. Hints: `exercises/L18_hints.md`. Reference solution: `exercises/L18_solution.md`.

## 13. Lesson summary

- Twelve-factor configuration separates values that change between environments from the image; never bake environment-specific values into the image.
- Variable scopes narrow from organisation to repository to environment to workflow to job to step; a narrower scope wins when names collide.
- GitHub environments hold scoped variables (`vars.*`) and secrets (`secrets.*`), with protection rules (required reviewers, wait timers, deployment branch/tag policies); protection rules are available on Free only for public repositories.
- Promote by digest: capture the digest in the build job's output, use it in every downstream deployment job. This prevents mutable-tag drift.
- Ephemeral self-hosted runners leave no state between jobs; never use non-ephemeral runners for jobs that access secrets on public repositories with fork triggers.
- Environment deployment history records who deployed what, from which branch, to which URL, at what time.

**Next:** C11-L19 covers pipeline secrets classification and OIDC workload identity federation.

## 14. Further learning

All optional.

- **GitHub Actions environments documentation** (GitHub): creating environments, protection rules, variables, secrets, deployment history. https://docs.github.com/en/actions/deployment/targeting-different-environments/using-environments-for-deployment
- **GitHub Actions security hardening** (GitHub): self-hosted runner security, secrets best practices, fork pull request risks. https://docs.github.com/en/actions/security-guides/security-hardening-for-github-actions
- **Twelve-factor app methodology** (Adam Wiggins): factor III on configuration. https://12factor.net/config
- **docker/build-push-action** (Docker): digest output, push modes, caching. https://github.com/docker/build-push-action
