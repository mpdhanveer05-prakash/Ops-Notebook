# C11-LAB10: Three pipelines, three silent failures

**Tier:** saas-free. **Cost:** Free (uses the accounts and runners from C11-LAB03, C11-LAB08, C11-LAB09). **Time:** 90 to 120 minutes. **Automation:** manual (broken-start lab across three platforms).

## Objective

Start from three broken branches — one on GitHub, one on GitLab, one on Bitbucket — each with a symptom but no error message. Diagnose and fix each silent failure, add linting to prevent recurrence, and write a short note per pipeline. Success: all three pipelines run and fail on a planted failing test, and the linters (`actionlint`, GitLab CI Lint) pass locally.

## Environment and cost

- The GitHub, GitLab and Bitbucket accounts and self-hosted runners from C11-LAB03, C11-LAB08 and C11-LAB09.
- `actionlint` installed locally (macOS: `brew install actionlint`; Linux: download from GitHub releases).

## Prerequisites

C11-L10 (the lesson), C11-LAB03, C11-LAB08, C11-LAB09.

## The three broken scenarios

| # | Platform | Symptom | Do not look at the code yet |
|---|---|---|---|
| 1 | GitHub Actions | The workflow never triggers on pull requests | Push a branch and open a PR; nothing appears in the Actions tab |
| 2 | GitLab CI/CD | The pipeline runs but the test job is missing on merge requests | Open an MR; the pipeline graph has no test job |
| 3 | Bitbucket Pipelines | The pipeline passes without running tests | The step log shows "passed" but no test output |

## Steps

1. **Check out each broken branch** (provided in the lab repository).
2. **Apply the diagnostic method** from C11-L07 and C11-L10: symptom → what does not appear → what condition/filter is wrong → reproduce → fix.
3. **Fix each pipeline** without disabling any check or test.
4. **Add linting:**
   - GitHub: run `actionlint` locally and fix any findings.
   - GitLab: use the pipeline editor's "Validate" or the CI Lint API to confirm no errors.
   - Bitbucket: add `set -euo pipefail` to the top of every step script.
5. **Plant a failing test** in each repository and confirm the fixed pipeline fails with a readable error.
6. **Write a one-paragraph note** per pipeline covering: symptom, cause (which keyword was wrong), fix and prevention tool.

## Common fixes (do not read until you have tried)

- GitHub: a missing `pull_request:` trigger in `on:`, or a `paths:` filter that excludes the changed files.
- GitLab: a `rules: - if:` condition using `$CI_COMMIT_BRANCH` that is empty on MR pipelines.
- Bitbucket: `pytest ... || true` suppressing the exit code.

## Success criteria

- All three pipelines run and the planted failing test fails each pipeline with a readable error.
- `actionlint` and the GitLab CI Lint API report no errors on the fixed workflows.
- Each note covers: symptom, cause, fix and prevention tool.
