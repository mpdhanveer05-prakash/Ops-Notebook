# C11-L10 Three pipelines, three silent failures: reference solution

The three broken branches and their fixes are in `labs/LAB10_Three_Pipelines_Three_Silent_Failures/`.

## Fault 1: GitHub Actions — workflow never triggers on pull requests

**Root cause:** The `on:` block only had `push: branches: [main]` and a `paths:` filter that excluded the changed files.

**Fix:**
```yaml
on:
  push:
    branches: [main]
    paths: ['orders-api/**', '.github/workflows/orders-api.yml']
  pull_request:
    branches: [main]
    paths: ['orders-api/**', '.github/workflows/orders-api.yml']
```

**Prevention:** Add a linting step in the README for contributors. Run `actionlint` in the pipeline itself as a job on `workflow_call`.

## Fault 2: GitLab CI/CD — test job missing on merge request pipelines

**Root cause:** The test job had `rules: - if: '$CI_COMMIT_BRANCH'`, which is only defined for branch pipelines. On MR pipelines, `$CI_COMMIT_BRANCH` is empty, so the condition evaluated to false and the job was excluded.

**Fix:**
```yaml
test:
  rules:
    - if: '$CI_PIPELINE_SOURCE == "merge_request_event"'
    - if: '$CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH'
```

**Prevention:** Use the GitLab CI Lint API's `dry_run` mode to preview which jobs run for each pipeline source before merging.

## Fault 3: Bitbucket Pipelines — pytest passes without running tests

**Root cause:** The script had `pytest worker/ || true` which suppresses the pytest exit code. The step always exited 0.

**Fix:**
```yaml
script:
  - set -euo pipefail
  - python -m venv .venv && . .venv/bin/activate
  - pip install pytest
  - pytest worker/
```

**Prevention:** Use `set -euo pipefail` at the top of every step script. Never append `|| true` to a test command.

## Marking the lab

- All three pipelines run and show the planted failing test as a failed job with a readable error message.
- `actionlint` and the GitLab CI Lint API both run locally and report no errors on the fixed workflows.
- A short note per pipeline covers: symptom, cause (which keyword/condition was wrong), fix and prevention tool.
