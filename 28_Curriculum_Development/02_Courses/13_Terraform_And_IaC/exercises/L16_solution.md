# C13-L16 IaC pipelines and GitOps for infrastructure: reference solution and marking notes

The reference code is in `labs/LAB16_A_Reviewed_Pipeline_For_The_Brewbase_Infrastructure/`; `solution.sh` provides the workflow files. This solution covers the broader practical assignment.

## Workflow overview

`.github/workflows/terraform.yml` — PR and main pipeline:

```yaml
name: Terraform

on:
  pull_request:
    paths: ['infra/**']
  push:
    branches: [main]
    paths: ['infra/**']

permissions:
  contents: read
  pull-requests: write
  id-token: write   # needed for OIDC (cloud labs)

jobs:
  plan:
    if: github.event_name == 'pull_request'
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: hashicorp/setup-terraform@v3
      - run: terraform fmt -check infra/
      - run: terraform -chdir=infra validate
      - run: tflint --chdir=infra
      - run: terraform -chdir=infra test
      - run: terraform -chdir=infra plan -out=plan.bin
      - run: terraform -chdir=infra show -no-color plan.bin > plan.txt
      - uses: actions/github-script@v7   # post plan summary to PR
        with:
          script: |
            const plan = require('fs').readFileSync('plan.txt','utf8').slice(0,65000);
            github.rest.issues.createComment({...});
      - uses: actions/upload-artifact@v4
        with: { name: plan, path: infra/plan.bin }

  apply:
    if: github.event_name == 'push'
    runs-on: ubuntu-latest
    environment: production   # manual approval gate
    steps:
      - uses: actions/checkout@v4
      - uses: hashicorp/setup-terraform@v3
      - uses: actions/download-artifact@v4
        with: { name: plan, path: infra/ }
      - run: terraform -chdir=infra apply plan.bin
```

## Drift detection workflow

`.github/workflows/drift.yml`:

```yaml
name: Drift detection

on:
  schedule:
    - cron: '0 2 * * *'
  workflow_dispatch:

jobs:
  drift:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: hashicorp/setup-terraform@v3
      - id: plan
        run: terraform -chdir=infra plan -detailed-exitcode
        continue-on-error: true
      - if: steps.plan.outputs.exitcode == '2'
        uses: actions/github-script@v7
        with:
          script: |
            github.rest.issues.create({
              owner: context.repo.owner, repo: context.repo.repo,
              title: 'Infrastructure drift detected',
              body: 'The nightly plan shows changes. Review and apply or update IaC.'
            });
```

## Marking notes

| Criterion | Evidence |
|---|---|
| PR blocked on policy violation | Trivy/Checkov gate fails on a bad PR |
| Clean PR applies after approval | Apply job runs with saved plan from plan job |
| Saved plan passed between jobs | Artifact uploaded/downloaded |
| Drift job creates issue on exit 2 | `workflow_dispatch` trigger + manual drift produces issue |
| No fresh plan on apply | `terraform apply plan.bin` — no `plan` command in apply job |

Common errors: running `terraform apply` without the plan file; using `continue-on-error: true` on `fmt -check` (gate is bypassed); not setting `environment` for manual approval (apply runs without review).
