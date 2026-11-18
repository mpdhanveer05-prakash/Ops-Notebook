# C13-LAB16 A reviewed pipeline for the Brewbase infrastructure

> Lesson: [C13-L16 IaC pipelines and GitOps for infrastructure](../../lessons/L16_IaC_Pipelines_And_GitOps_For_Infrastructure.md) · Tier: `saas-free` · Cost: free on a public GitHub repository · About 45 minutes · Status: draft, not yet run end to end

## Objective

Build a GitHub Actions workflow that runs `fmt`, `validate`, TFLint, `terraform test`, Trivy, Checkov and a plan on pull requests, posts the plan summary as a PR comment, applies the saved plan to a kind cluster inside the runner after manual approval, and runs a nightly drift check that opens an issue when the plan is not empty.

## Environment and cost

Ubuntu 24.04 with Docker Engine and kind (the runner provides these). A public GitHub repository with GitHub-hosted runners. No cloud credentials — the pipeline targets a kind cluster created inside the runner. Free on a public repository.

## Prerequisites

Sections 1 to 7 of C13-L16. A GitHub account and an empty public repository. The Brewbase infrastructure configuration from LAB14 or LAB15 (or any configuration you are comfortable working with).

## Tools and versions

- Terraform 1.11+ or OpenTofu 1.9+
- TFLint 0.55+
- Trivy 0.55+
- Checkov 3.2+
- GitHub Actions (hosted runners, ubuntu-latest)

## What you will build

```
.github/workflows/
  terraform.yml    PR gates (fmt, validate, lint, test, scan, plan) and apply on merge
  drift.yml        nightly drift detection with issue creation on exit code 2
infra/
  main.tf          Brewbase kind cluster + Helm release configuration
  ...
```

## Steps

1. Fork or create a repository and push the Brewbase infrastructure configuration to `infra/`.
2. Create `.github/workflows/terraform.yml` with two jobs: `plan` (on pull_request) and `apply` (on push to main, with an `environment` gate for manual approval).
3. In the plan job, run all gates in order: `fmt -check`, `validate`, `tflint`, `terraform test`, `trivy config plan.json`, `checkov -f plan.json`, then `terraform plan -out=plan.bin`.
4. Post the plan output as a PR comment using `actions/github-script`.
5. Upload `plan.bin` as an artifact; in the apply job, download it and run `terraform apply plan.bin`.
6. Create `.github/workflows/drift.yml` with a `schedule: cron` trigger. On exit code 2 from `terraform plan -detailed-exitcode`, open a GitHub issue.
7. Test the pipeline: open a PR with a policy violation (open SSH port) and verify the pipeline blocks. Fix it, re-push, verify the plan is clean, and approve the apply.
8. Trigger the drift check manually with `workflow_dispatch` to verify the drift issue is created when you make a manual change.

## Validation

After the full pipeline run:
- A PR with a policy violation must show a failed check.
- A clean PR must show a plan summary comment and allow the apply after approval.
- After `workflow_dispatch` on the drift workflow with a manual change in place, a GitHub issue titled "Infrastructure drift detected" must exist.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `terraform: command not found` in runner | hashicorp/setup-terraform step missing | Add `uses: hashicorp/setup-terraform@v3` before terraform steps |
| Plan artifact not found in apply job | Upload step not reached (earlier step failed) | Check plan job logs; fix failing gate |
| `environment` gate not shown in apply job | No `environments` configured in repository settings | Create the environment in Settings → Environments |
| Drift job does not create issue | Exit code is 0 (no drift) or `id-token: write` missing | Make a manual change and re-trigger; check `permissions` block |

## Cleanup

Delete the GitHub repository when done, or delete the `.github/workflows/` files to stop the pipeline. No cloud resources are created by this lab.

## Stretch goals

- Add OIDC authentication to a cloud provider for the apply step (remove dummy credentials).
- Replace `hashicorp/setup-terraform` with the OpenTofu equivalent and test both tools.
- Add a Slack notification on drift detection using an incoming webhook secret.
