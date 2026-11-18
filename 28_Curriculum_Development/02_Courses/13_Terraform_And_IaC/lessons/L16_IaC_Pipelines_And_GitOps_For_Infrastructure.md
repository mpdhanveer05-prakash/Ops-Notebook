---
id: C13-L16
course: C13
module: C13-M5
title: IaC pipelines and GitOps for infrastructure
level: advanced
type: hands-on
estimated_minutes: 150
prerequisites: [C13-L15, C11-L19]
environment: local-k8s
cost: "Free. GitHub Actions, kind, Terraform/OpenTofu and open-source scanners; no cloud accounts required for the core lab."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Docker Engine", "kind 0.26+", "Terraform 1.11+ or OpenTofu 1.9+", "TFLint 0.55+", "Trivy 0.55+", "Checkov 3.2+", "GitHub Actions (hosted runner or act for local testing)"]
diagrams: []
labs: [C13-LAB16]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# IaC pipelines and GitOps for infrastructure

## 1. Lesson introduction

Applying Terraform from a laptop is fine for learning. In a team, it means anyone with credentials can apply anything, there is no audit trail, and approving a change is an honour system. A proper IaC pipeline moves the apply into automation: code review, automated checks, a saved plan reviewed by a human, and a provable audit trail. Done well, the pipeline is safer than manual apply — not just faster.

This lesson teaches you to build a complete pipeline: `fmt` and `validate` on pull request, TFLint, `terraform test`, Trivy and Checkov scans, `terraform plan -out` with the plan posted to the PR, and `terraform apply` of the saved plan after approval. You will also learn how to authenticate pipelines to clouds with OIDC (no stored keys), how to run nightly drift detection, and what GitOps for infrastructure means and how it compares to pipeline-driven applies.

**The problem this lesson solves:** the Brewbase team runs `terraform apply` from laptops with long-lived credentials stored in `~/.aws/credentials`. When an engineer leaves, rotating credentials is a manual scramble. This lesson replaces that with OIDC-federated short-lived credentials and a pipeline that cannot apply without a merged, reviewed plan.

## 2. Prerequisites

- [C13-L15](L15_Static_Scanning_And_An_Introduction_To_Policy_As_Code.md): scanning tools and policy gates.
- C11-L19 (GitHub Actions fundamentals): workflow syntax, jobs, steps, secrets, artifacts.

**Self-check:**

1. What does `terraform plan -out=plan.out` produce? (A binary plan file that `apply` can consume exactly.)
2. What is OIDC federation? (An authentication protocol where the pipeline requests a short-lived cloud token by presenting a signed JWT from the CI provider.)
3. What is the difference between a pull request plan and an apply? (A plan shows what would change; an apply executes those changes.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Design a pipeline that formats, validates, tests, scans and plans on pull request and applies a saved plan after approval.
2. Authenticate pipelines to clouds with OIDC federation instead of stored long-lived keys.
3. Schedule drift detection that opens an issue when a plan is not empty.
4. Explain GitOps for infrastructure (pull-based reconcilers) and compare it with pipeline-driven applies.

## 4. Conceptual explanation

### 4.1 Pipeline stages

A complete IaC pipeline has two phases: **pull request checks** and **merge-triggered apply**.

**Pull request phase (no cloud changes):**
1. `terraform fmt -check` — formatting
2. `terraform validate` — syntax and type correctness
3. `tflint` — linting
4. `terraform test` — plan-mode unit tests
5. `trivy config .` and `checkov -d .` — security scanning
6. `terraform plan -out=plan.out` — generate and save the plan
7. Post plan summary to the pull request as a comment
8. Post Infracost diff (optional)

**Merge phase (cloud changes):**
9. `terraform apply plan.out` — apply the exact saved plan

The plan file is saved as a CI artefact between phases. This guarantees that what was reviewed is exactly what gets applied.

### 4.2 Plan file sensitivity

Plan files can contain sensitive values (passwords, tokens read from data sources). Treat them as secrets:
- Store plan artefacts with restricted access.
- Never print the plan file contents in CI logs.
- Use `terraform show -json plan.out | jq 'del(.configuration, .prior_state)'` to strip sensitive sections before posting to a PR.

### 4.3 OIDC federation

Instead of storing a cloud credential as a CI secret, OIDC federation lets the pipeline request a short-lived token at runtime:

1. The CI provider (GitHub Actions) issues a signed JWT containing the repository, branch, and workflow identity.
2. The cloud provider (AWS, Azure, GCP) is configured to trust that JWT from the specific CI provider.
3. The workflow exchanges the JWT for a short-lived cloud token with the minimum permissions for the job.

```yaml
# GitHub Actions OIDC for AWS
permissions:
  id-token: write
  contents: read

steps:
  - uses: aws-actions/configure-aws-credentials@v4
    with:
      role-to-assume: arn:aws:iam::123456789012:role/terraform-ci
      aws-region: eu-west-1
```

Credentials expire when the job ends. No rotation needed. No leaked secrets in `~/.aws/credentials`.

### 4.4 Concurrency control in CI

Two simultaneous applies to the same state file corrupt the state. Protect with:
1. **Terraform state locking** (native; blocks if another hold is active).
2. **GitHub Actions concurrency groups**: `concurrency: { group: "terraform-${{ github.ref }}", cancel-in-progress: false }`.

Never set `cancel-in-progress: true` for apply jobs — it can leave infrastructure half-applied.

### 4.5 Drift detection

```bash
# Returns exit code 0 if no changes, 2 if changes detected, 1 if error
terraform plan -detailed-exitcode -out=drift.plan 2>&1
EXIT_CODE=$?
if [ $EXIT_CODE -eq 2 ]; then
  echo "Drift detected" && gh issue create --title "Infrastructure drift detected" --body "$(terraform show drift.plan)"
fi
```

Schedule this in a cron workflow. Drift means someone changed infrastructure outside Terraform; it should be investigated, not silently accepted.

### 4.6 GitOps for infrastructure vs pipeline-driven applies

| Dimension | Pipeline-driven apply | GitOps (pull-based) |
|---|---|---|
| Trigger | Merge to main | Continuous reconciliation |
| Who applies | CI runner | In-cluster controller (Atlantis, Weave GitOps, Flux TF controller) |
| Drift correction | Only on next run | Automatic on next reconciliation |
| Auditability | CI job logs | Controller events + Git history |
| Examples | GitHub Actions, GitLab CI | Atlantis, Flux Terraform controller, Crossplane |

**OpenGitOps principles applied to infrastructure:**
1. The desired state is declared in Git (infrastructure as code is already there).
2. The desired state is versioned and immutable (Git history).
3. Software agents automatically apply the desired state (the reconciler).
4. The actual state is continuously observed and corrected.

### Key terms

| Term | Meaning |
|---|---|
| Saved plan | A binary plan file (`plan.out`) that `terraform apply` executes exactly |
| OIDC federation | Exchanging a CI provider JWT for a short-lived cloud credential |
| Drift detection | Running `terraform plan` on a schedule to detect out-of-band changes |
| `-detailed-exitcode` | Plan flag: exit 0 = no changes, 2 = changes, 1 = error |
| Concurrency group | CI mechanism to serialize runs against the same resource |
| Atlantis | Open-source server that runs Terraform on pull request comments |
| GitOps | Infrastructure managed by a continuous reconciler reading desired state from Git |

## 5. Architecture and working principles

```mermaid
%% C13-D11
flowchart TD
    subgraph PR["Pull request"]
        FMT["fmt -check"]
        VAL["validate"]
        LINT["tflint"]
        TEST["terraform test"]
        SCAN["trivy + checkov"]
        PLAN["terraform plan -out"]
        COMMENT["Post plan summary to PR"]
    end

    subgraph Merge["After merge to main"]
        APPLY["terraform apply plan.out\n(saved artefact)"]
        VERIFY["kubectl get pods\nsmoke test"]
    end

    subgraph Nightly["Nightly cron"]
        DRIFT["terraform plan -detailed-exitcode"]
        ISSUE["gh issue create\n(if exit code 2)"]
    end

    FMT --> VAL --> LINT --> TEST --> SCAN --> PLAN --> COMMENT
    COMMENT -->|Human review + merge| APPLY
    APPLY --> VERIFY
    DRIFT -->|exit 2| ISSUE
```

## 6. Real-world engineering examples

**E-commerce platform:** a GitHub Actions workflow runs the full PR pipeline in under 4 minutes. The plan summary is posted as a PR comment using `terraform show -json plan.out | jq`. Applies run in a separate GitHub Environment with a required reviewer. OIDC federation to AWS means no stored IAM keys; credentials expire in 15 minutes.

**SaaS startup:** Atlantis runs on a Kubernetes pod with a PersistentVolume for Terraform state. Engineers comment `atlantis plan` on a PR; Atlantis posts the plan. `atlantis apply` applies after the required approval. The team avoids GitHub Actions complexity for a small configuration surface.

**Financial services:** a nightly drift detection workflow runs for all 40 Terraform roots. Any non-empty plan opens a Jira ticket via API. The team investigates every drift ticket within 24 hours; unreviewed drift is a compliance finding.

## 7. Technical demonstration

### 7.1 GitHub Actions PR pipeline (abbreviated)

```yaml
# .github/workflows/terraform-pr.yml
name: Terraform PR checks

on:
  pull_request:
    paths: ["infra/**"]

permissions:
  id-token: write
  contents: read
  pull-requests: write

concurrency:
  group: "terraform-${{ github.ref }}"
  cancel-in-progress: false

jobs:
  checks:
    runs-on: ubuntu-latest
    defaults:
      run:
        working-directory: infra/

    steps:
      - uses: actions/checkout@v4

      - uses: opentofu/setup-opentofu@v1
        with:
          tofu_version: "1.9.0"

      - name: Format check
        run: tofu fmt -check -recursive

      - name: Init
        run: tofu init -backend=false

      - name: Validate
        run: tofu validate

      - name: TFLint
        run: |
          curl -s https://raw.githubusercontent.com/terraform-linters/tflint/master/install_linux.sh | bash
          tflint --format compact

      - name: Test (plan-mode)
        run: tofu test

      - name: Trivy scan
        uses: aquasecurity/trivy-action@master
        with:
          scan-type: config
          scan-ref: infra/
          severity: HIGH,CRITICAL
          exit-code: 1

      - name: Plan
        id: plan
        run: tofu plan -out=plan.out -no-color 2>&1 | tee plan.txt

      - name: Post plan to PR
        uses: actions/github-script@v7
        with:
          script: |
            const fs = require('fs');
            const plan = fs.readFileSync('infra/plan.txt', 'utf8').slice(0, 65536);
            github.rest.issues.createComment({
              issue_number: context.issue.number,
              owner: context.repo.owner,
              repo: context.repo.repo,
              body: `## Terraform Plan\n\`\`\`\n${plan}\n\`\`\``
            });

      - name: Upload plan artefact
        uses: actions/upload-artifact@v4
        with:
          name: terraform-plan
          path: infra/plan.out
```

### 7.2 Apply workflow (runs after merge)

```yaml
# .github/workflows/terraform-apply.yml
name: Terraform apply

on:
  push:
    branches: [main]
    paths: ["infra/**"]

  workflow_dispatch:

environment: production   # requires a manual approval reviewer

jobs:
  apply:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: opentofu/setup-opentofu@v1
        with:
          tofu_version: "1.9.0"
      - uses: actions/download-artifact@v4
        with:
          name: terraform-plan
          path: infra/
      - run: tofu init
        working-directory: infra/
      - run: tofu apply plan.out
        working-directory: infra/
```

### 7.3 Nightly drift detection

```yaml
# .github/workflows/drift.yml
name: Drift detection

on:
  schedule:
    - cron: "0 2 * * *"   # 02:00 UTC daily

jobs:
  detect:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: opentofu/setup-opentofu@v1
      - run: tofu init
        working-directory: infra/
      - name: Detect drift
        id: drift
        run: |
          tofu plan -detailed-exitcode -out=drift.plan 2>&1
          echo "exit_code=$?" >> $GITHUB_OUTPUT
        working-directory: infra/
        continue-on-error: true
      - name: Open issue on drift
        if: steps.drift.outputs.exit_code == '2'
        run: |
          gh issue create \
            --title "Infrastructure drift detected $(date +%F)" \
            --body "Run \`tofu plan\` in infra/ to see the drift."
        env:
          GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}
```

### 7.4 Testing the pipeline locally with `act`

```bash
# Install act (GitHub Actions local runner)
curl -s https://raw.githubusercontent.com/nektos/act/master/install.sh | sudo bash

# Run the PR pipeline locally
act pull_request -j checks --container-architecture linux/amd64
```

## 8. Hands-on lab

**Lab C13-LAB16:** "A reviewed pipeline for the Brewbase infrastructure"

Build a GitHub Actions workflow that runs `fmt`, `validate`, TFLint, `terraform test`, Trivy, Checkov and a plan on pull requests, posts the plan summary, applies the saved plan to a kind cluster in the runner after approval, and runs a nightly drift check. Optionally test locally with `act`.

Follow the instructions in [labs/LAB16_Reviewed_Pipeline_Brewbase/README.md](../labs/LAB16_Reviewed_Pipeline_Brewbase/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Apply step uses a different plan than what was reviewed | Plan was re-generated between PR and merge | Download the saved plan artefact; never re-plan before apply |
| `Error: state file is locked` in CI | Two workflows are running simultaneously against the same state | Add a concurrency group to the workflow |
| OIDC token request fails with `AuthorizationError` | The cloud IAM role trust policy does not match the GitHub repo/branch | Check the role's trust condition matches `token.actions.githubusercontent.com` claims |
| Drift detection always shows no changes | The plan is reading a different state than the live infrastructure | Verify the backend config in CI matches the one the team uses manually |
| Plan summary is truncated in PR comment | Plan output exceeds GitHub comment limit (65 536 chars) | Trim the output or post a link to the artefact |
| `cancel-in-progress: true` leaves half-applied infrastructure | A second PR merged while an apply was running | Never set `cancel-in-progress: true` on apply jobs |
| Nightly drift job exits with code 1 (error) | Backend or provider init failed | Check CI logs for `terraform init` failures; ensure credentials are valid |

## 10. Best practices

1. **Never apply a re-generated plan.** The plan artefact from the PR is the only one that gets applied; re-planning after review breaks the review guarantee.
2. **Use OIDC federation for all cloud providers.** No stored long-lived keys in CI secrets.
3. **Restrict apply to a protected GitHub Environment.** This adds a manual approval step and an audit log.
4. **Keep plan-only permissions separate from apply permissions.** The PR workflow needs read access; the apply workflow needs write access.
5. **Use `continue-on-error: false` for security scan steps.** A scan failure must block the pipeline.
6. **Post the plan to the PR; never auto-apply without review.** Infrastructure changes must be reviewed by a human.
7. **Treat plan files as sensitive artefacts.** Restrict access; do not log their contents.

## 11. Knowledge check

1. Why is a saved plan file used for the apply step rather than running `terraform plan` again at apply time?
   - a) `terraform plan` is too slow to run twice
   - b) Re-planning may produce a different plan if infrastructure changed between PR and merge ✓
   - c) The apply step does not have network access
   - d) `terraform apply` requires a plan file by default

2. What GitHub Actions concurrency setting prevents two applies from running simultaneously?
   - a) `max-parallel: 1`
   - b) `concurrency: { group: "terraform-main", cancel-in-progress: false }` ✓
   - c) `strategy: { fail-fast: true }`
   - d) `needs: [plan]`

3. What exit code does `terraform plan -detailed-exitcode` return when drift is detected?
   - a) 0
   - b) 1
   - c) 2 ✓
   - d) 3

4. OIDC federation eliminates the need for:
   - a) A cloud IAM role
   - b) Long-lived credentials stored in CI secrets ✓
   - c) The `aws-actions/configure-aws-credentials` action
   - d) A GitHub Environment

5. What is the key difference between GitOps (Atlantis/Flux) and pipeline-driven applies?
   - a) GitOps applies on every commit; pipelines only apply on merge
   - b) GitOps uses a continuous reconciler that corrects drift automatically; pipelines apply only when triggered ✓
   - c) GitOps requires a Kubernetes cluster; pipelines do not
   - d) GitOps is only for application code

6. Which Terraform plan flag returns a non-zero exit code when there are changes to apply?
   - a) `-out`
   - b) `-no-color`
   - c) `-detailed-exitcode` ✓
   - d) `-refresh=false`

7. Why should `cancel-in-progress: true` never be set for Terraform apply jobs?
   - a) It makes the job run slower
   - b) Cancelling a mid-apply job can leave infrastructure in a half-applied state ✓
   - c) GitHub Actions does not support it
   - d) It breaks the OIDC token exchange

## 12. Practical assignment

1. Write a GitHub Actions workflow with two jobs: a `plan` job that runs on pull requests (fmt, validate, TFLint, Trivy, `tofu plan -out`) and an `apply` job that runs on push to `main` using the saved plan artefact.
2. Add a concurrency group to prevent simultaneous applies.
3. Add a step that posts the plan output as a PR comment.
4. Write a second workflow (`drift.yml`) that runs nightly at 02:00 UTC, plans with `-detailed-exitcode`, and creates a GitHub issue if exit code is 2.
5. Test the PR workflow locally using `act` and verify the plan comment appears.

## 13. Lesson summary

An IaC pipeline enforces the review-then-apply contract: checks run on pull request, the saved plan is reviewed by a human, and the exact saved plan is applied after merge. OIDC federation replaces long-lived stored credentials with short-lived tokens that expire when the job ends. Concurrency groups prevent simultaneous applies that would corrupt state. Drift detection on a cron schedule catches out-of-band changes before they become incidents. GitOps tools (Atlantis, Flux Terraform controller) take this further with continuous reconciliation, automatically correcting drift.

## 14. Further learning

- GitHub Actions documentation: [OIDC federation](https://docs.github.com/en/actions/security-for-github-actions/security-hardening-your-deployments/configuring-openid-connect-in-cloud-providers)
- OpenTofu GitHub Action: [https://github.com/opentofu/setup-opentofu](https://github.com/opentofu/setup-opentofu)
- Atlantis: [https://www.runatlantis.io/](https://www.runatlantis.io/)
- OpenGitOps principles: [https://opengitops.dev/](https://opengitops.dev/)
- Next lesson: [L17 - Pulumi: infrastructure in a general-purpose language](L17_Pulumi_Infrastructure_In_A_General_Purpose_Language.md)
