# C11-LAB29: The broken-pipeline bank

**Tier:** saas-free. **Cost:** Free (uses all accounts and runners from earlier labs). **Time:** 120 to 180 minutes. **Automation:** manual (broken-start capstone lab).

## Objective

Work through a bank of ten broken pipelines — two per platform (GitHub Actions, GitLab CI/CD, Jenkins, Azure Pipelines, Bitbucket Pipelines) — each with a realistic silent or misleading failure. Apply the five-step troubleshooting method from C11-L07 and C11-L29: read the symptom, narrow the layer, form a hypothesis, test it, fix it and prevent recurrence. Success: all ten pipelines run to green; each fix is documented with the symptom, cause, fix and prevention tool; and the five linting/validation checks pass.

## Environment and cost

- All CI/CD accounts and self-hosted runners set up across the course (GitHub, GitLab, Jenkins, Azure DevOps, Bitbucket Cloud).
- All failures are planted in branches of the lab repository; no additional infrastructure is required beyond what earlier labs set up.

## Prerequisites

C11-L29 (the lesson) and all earlier labs (C11-LAB01 through C11-LAB28). This is the capstone lab.

## The ten broken pipelines

| # | Platform | Symptom category |
|---|---|---|
| 1 | GitHub Actions | Silent: workflow never triggers |
| 2 | GitHub Actions | Misleading: workflow passes but artifact is empty |
| 3 | GitLab CI/CD | Silent: job missing on merge requests |
| 4 | GitLab CI/CD | Misleading: downstream pipeline never starts |
| 5 | Jenkins | Silent: build succeeds but no test results |
| 6 | Jenkins | Misleading: Declarative syntax error buried in console |
| 7 | Azure Pipelines | Silent: deployment stage skipped without explanation |
| 8 | Azure Pipelines | Misleading: variable expansion produces empty string |
| 9 | Bitbucket Pipelines | Silent: step passes with no test output |
| 10 | Bitbucket Pipelines | Misleading: parallel steps serialise unexpectedly |

Do not read the hints below until you have attempted each pipeline.

## Steps

1. **Check out each broken branch** from the lab repository.
2. **Apply the five-step method** to each pipeline in order.
3. **Fix the pipeline** without disabling any check or test.
4. **Add a prevention measure** (linting, schema validation, `set -euo pipefail`, etc.) appropriate to the platform.
5. **Document each fix** in a file `troubleshooting-log.md` with four fields per entry: symptom, root cause, fix applied, prevention added.
6. **Run the validation suite**:
   - GitHub: `actionlint` on both workflows, zero errors.
   - GitLab: CI Lint API or pipeline editor Validate, zero errors.
   - Jenkins: `jenkins-job-builder test` or the declarative linter, zero errors.
   - Azure: `az pipelines` validate (if CLI available) or the YAML editor's validate.
   - Bitbucket: `set -euo pipefail` added to all step scripts, `yamllint` zero errors.

## Hints (do not read until you have tried)

- GitHub #2: `upload-artifact` with a `path:` glob that matches nothing silently uploads an empty archive.
- GitLab #4: `needs:` referencing a job that only runs on `main` causes the downstream trigger to be skipped on branches.
- Jenkins #5: `junit` step with a file path that does not match any XML — Jenkins records "no tests" as a pass.
- Azure #7: a stage `condition:` that references a variable set only in a variable group linked to production, which is not available in the dev run.
- Bitbucket #10: `parallel:` steps that all declare the same `size:` larger than the account's runner capacity — they queue instead of running in parallel.

## Success criteria

- All ten pipelines run to green after your fixes.
- `troubleshooting-log.md` has ten entries, each with symptom, root cause, fix and prevention.
- All five linting/validation checks pass.
- Each planted prevention measure (linting, pipefail, schema check) would catch the original failure before it reached CI.
