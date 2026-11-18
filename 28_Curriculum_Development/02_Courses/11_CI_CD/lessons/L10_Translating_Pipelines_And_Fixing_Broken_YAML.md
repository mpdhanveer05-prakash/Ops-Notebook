---
id: C11-L10
course: C11
module: C11-M3
title: Translating pipelines and fixing broken YAML
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C11-L03, C11-L08, C11-L09]
environment: saas-free
cost: "Free with own runners"
tools: ["actionlint", "A text editor with YAML schema support (VS Code + YAML extension)", "curl", "git"]
diagrams: []
labs: [C11-LAB10]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Translating pipelines and fixing broken YAML

## 1. Lesson introduction

The Brewbase team grows. The front end is on GitLab. The Python worker is on Bitbucket. The orders-api is on GitHub. The .NET inventory-api is migrating from Jenkins to Azure Pipelines. A new developer needs to fix a broken deploy in GitLab CI/CD, but they only know GitHub Actions. Another developer needs to move a Jenkins job to Bitbucket Pipelines and has never used either. And somewhere in every codebase, there is a pipeline that never runs the right jobs because a `rules:` condition, a path filter or an `on:` trigger is silently wrong.

This lesson addresses two skills that every DevOps engineer needs regardless of which CI/CD platform they primarily use: mapping concepts across platforms to read an unfamiliar pipeline, and diagnosing the class of failures that prevent pipelines from starting at all—YAML syntax errors, expression evaluation mistakes, and filter conditions that silently skip the jobs you wanted to run.

**The problem this lesson solves:** reading pipelines written for a system you do not know, validating them before pushing, and fixing the silent failures that make jobs disappear without an error message.

## 2. Prerequisites

- [C11-L03 Node.js CI for orders-api](L03_Node_Js_CI_For_Orders_Api.md): GitHub Actions workflow syntax.
- [C11-L08 GitLab CI/CD for the React web front end](L08_GitLab_CI_CD_For_The_React_Web_Front_End.md): GitLab `.gitlab-ci.yml` syntax and concepts.
- [C11-L09 Bitbucket Pipelines for the Python worker](L09_Bitbucket_Pipelines_For_The_Python_Worker.md): `bitbucket-pipelines.yml` syntax and concepts.

**Self-check:**

1. In GitHub Actions, what does `on: push: paths: ['src/**']` do? (Triggers the workflow only when a file under `src/` is pushed.)
2. In GitLab CI/CD, what does `rules: - if: '$CI_PIPELINE_SOURCE == "merge_request_event"'` do? (Runs the job only on merge request pipelines.)
3. What is `actionlint`? (A static analysis tool for GitHub Actions workflow files that catches YAML errors, expression syntax mistakes and undefined secrets.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Map pipeline concepts between GitHub Actions, GitLab CI/CD, Jenkins, Azure Pipelines and Bitbucket Pipelines.
2. Validate pipeline definitions before pushing with `actionlint`, the GitLab CI lint API and schema-aware editors.
3. Diagnose YAML, expression, rule and path faults that stop pipelines from starting or running the right jobs.
4. Choose between rewriting a pipeline by hand and using migration tooling when moving between CI systems.

## 4. Conceptual explanation

### 4.1 Concept mapping across five platforms

| Concept | GitHub Actions | GitLab CI/CD | Jenkins | Azure Pipelines | Bitbucket Pipelines |
|---|---|---|---|---|---|
| Pipeline definition file | `.github/workflows/*.yml` | `.gitlab-ci.yml` | `Jenkinsfile` | `azure-pipelines.yml` | `bitbucket-pipelines.yml` |
| Pipeline trigger | `on:` | `workflow:` / rules | `triggers{}` | `trigger:` | `pipelines:` sections |
| Unit of work | job | job | stage / step | job / step | step |
| Grouping of units | (workflow) | stage | stage | stage | (pipeline section) |
| Where work runs | runner | runner | agent / node | agent | runner |
| Environment variables | `env:` / `vars:` / secrets | predefined variables + CI/CD variables | `environment{}` / credentials | variables + variable groups | repository / workspace / deployment variables |
| File passed between jobs | artifact | artifact | stash / archive | artifact | artifact |
| Cached directory | cache | cache | cache step | cache | cache |
| Reusable task | action (`uses:`) | include / component | shared library | template | Pipe |
| Named deployment target | environment | environment | (not built-in) | environment | deployment environment |
| Conditional job | `if:` | `rules:` / `when:` | `when{}` | `condition:` | (no direct conditional; use `when:` in steps) |

### 4.2 YAML traps in pipeline files

YAML has several behaviours that cause silent, hard-to-diagnose errors in pipeline files:

**Boolean values without quotes:**

```yaml
# This is a boolean true in YAML, not the string "on":
on:
  push: ...

# In GitHub Actions this is intentional (the trigger keyword is `on`)
# In a Bitbucket YAML custom section named "on", quote it: "on"

# These are YAML boolean values, not strings:
value: yes    # true
value: no     # false
value: true   # true
value: on     # true
```

**Anchors and merge keys (supported by some parsers, ignored by others):**

```yaml
.common-step: &common
  image: python:3.12
  caches: [pip]

lint:
  <<: *common   # Merge key — works in GitLab, not in GitHub Actions, not in Bitbucket
  script: [ruff check .]
```

GitHub Actions YAML does not support anchors and merge keys. GitLab supports them. Bitbucket does not. Code copied between platforms silently breaks when anchors are used.

**Multi-line scripts:**

```yaml
# GitHub Actions: use | for multi-line, or separate run: keys
- run: |
    echo "line 1"
    echo "line 2"

# GitLab: script is a list; each entry is one shell command
script:
  - echo "line 1"
  - echo "line 2"

# Common mistake: using | inside a GitLab script list entry
script:
  - |
    echo "line 1"
    echo "line 2"    # This works in GitLab but is unnecessary; just use two list entries
```

**Tabs in YAML:** YAML forbids tab characters for indentation. A file that looks correct in a text editor may contain tabs introduced by a copy-paste. This causes `yaml.scanner.ScannerError: mapping values are not allowed here` with no useful line reference.

### 4.3 Expression syntax differences

| Platform | Expression syntax | Example |
|---|---|---|
| GitHub Actions | `${{ expression }}` | `${{ github.ref == 'refs/heads/main' }}` |
| GitLab CI/CD | `$VARIABLE` / `$CI_PREDEFINED` | `$CI_COMMIT_BRANCH == "main"` |
| Azure Pipelines (template) | `${{ parameters.name }}` | `${{ if eq(variables['Build.SourceBranch'], 'refs/heads/main') }}` |
| Azure Pipelines (runtime) | `$(variable)` | `$(Build.SourceBranch)` |
| Bitbucket Pipelines | `$VARIABLE` | `$BITBUCKET_BRANCH` |
| Jenkins (Groovy) | `${variable}` | `env.BRANCH_NAME == 'main'` |

**Azure Pipelines has two distinct expression syntaxes:** template expressions (`${{ }}`) are evaluated at compile time and can reference parameters; runtime expressions (`$()`) are evaluated when the step runs. Mixing them up causes the wrong value at the wrong time.

### 4.4 Rules and filters that silently skip jobs

**GitHub Actions `paths:` filter:**

```yaml
on:
  push:
    paths:
      - 'web/**'
```

A push that modifies only `README.md` skips the entire workflow without an error. This is intended but surprising when debugging why a workflow did not run.

**GitLab `rules: changes:`:**

```yaml
rules:
  - changes:
      - web/**
```

Same behaviour: if no file under `web/` changed, the job is skipped (not failed, skipped). Check the pipeline's skipped jobs list.

**GitHub Actions default branch filter:** `on: push` without a `branches:` filter runs on *every* branch. `on: push: branches: [main]` runs only on `main`. A workflow that should run on PRs but only has `on: push: branches: [main]` never runs on feature branches.

**GitLab `rules: - if:` without `when:` defaults to `when: on_success`:** A common mistake is adding a `rules:` block without testing that the condition actually evaluates to true. Use `when: always` to debug—it shows whether the condition is matching at all.

### 4.5 Working directories, checkout depth and missing tags

**Working directory:** Every CI platform checks out the repository at the workspace root. Relative paths in `script:` are relative to that root. A common error is running `npm ci` without `cd web/` first when the `package.json` is in a subdirectory.

**Checkout depth (shallow clone):** GitHub Actions, GitLab and Azure Pipelines all do a shallow clone by default (depth 1). This means `git log` and `git describe --tags` produce incorrect results. For semantic versioning based on tags, set fetch-depth to 0:

```yaml
# GitHub Actions
- uses: actions/checkout@v4
  with:
    fetch-depth: 0

# GitLab (in variables:)
variables:
  GIT_DEPTH: 0
```

**Missing tags:** `git describe --tags` fails with `fatal: No names found, cannot describe anything` on a shallow clone or in a repository with no tags. Always test version-derivation scripts in CI explicitly.

### Key terms

| Term | Definition |
|---|---|
| `actionlint` | A static analysis linter for GitHub Actions workflow YAML files |
| GitLab CI Lint API | The GitLab REST endpoint that validates a `.gitlab-ci.yml` and reports syntax and semantic errors |
| YAML anchor | A YAML reuse mechanism (`&name` / `*name`) that is supported in some CI parsers but not others |
| Merge key (`<<:`) | A YAML feature that merges a referenced mapping; not supported in GitHub Actions YAML |
| Template expression | An Azure Pipelines expression evaluated at compile time (`${{ }}`) |
| Runtime expression | An Azure Pipelines expression evaluated at job execution time (`$()`) |
| Shallow clone | A Git clone with limited history depth; causes `git describe` failures and incorrect commit counts |
| GitHub Actions Importer | A CLI tool that converts pipelines from other CI systems to GitHub Actions workflow YAML |

## 5. Architecture and working principles

```mermaid
%% C11-D05 Same pipeline, five tools (concept mapping)
flowchart LR
    EDIT[Edit pipeline YAML] --> LINT{Lint locally}
    LINT -->|actionlint / schema check| ERRORS{Errors?}
    ERRORS -->|Yes| FIX[Fix syntax / expressions]
    FIX --> LINT
    ERRORS -->|No| PUSH[git push]
    PUSH --> CI{Pipeline starts?}
    CI -->|No: pipeline never created| YAML_ERR[YAML parse error in platform]
    CI -->|Yes but jobs skipped| RULES_ERR[Rule / filter condition never matches]
    CI -->|Yes, jobs run| CHECK_JOBS{Right jobs run?}
    CHECK_JOBS -->|No| FILTER_ERR[paths / branches / tags filter too narrow]
    CHECK_JOBS -->|Yes| DONE[Pipeline correct]
    YAML_ERR & RULES_ERR & FILTER_ERR --> DIAGNOSE[Diagnose: check platform lint output\ncheck skipped jobs tab\ntest condition manually]
    DIAGNOSE --> FIX
```

## 6. Real-world engineering examples

**Case 1 — `on:` parsed as boolean:** A developer copied a GitHub Actions workflow into a Bitbucket YAML file as documentation. The word `on` at the top level was parsed as `true` by some linters, causing a confusing error. After quoting it (`"on":`), the error resolved, but the team learned to never copy pipeline YAML between platforms without reviewing every keyword.

**Case 2 — Azure Pipelines template vs runtime expression:** A team used `$(parameters.environment)` instead of `${{ parameters.environment }}` in an Azure Pipelines template. The parameter was always empty at runtime because `$()` does not expand template parameters; `${{ }}` does. The pipeline deployed to the wrong environment for two weeks before the bug was found.

**Case 3 — Path filter that excluded the fix:** A GitHub Actions workflow had `paths: ['src/orders-api/**']`. A developer fixed a bug in `src/shared/logger.ts`. The workflow never ran because `src/shared/` was not in the path filter. The fix deployed via a manual workflow run while the team updated the path filter.

**Case 4 — Migration tooling gap:** A team used GitHub Actions Importer to convert a Jenkins declarative pipeline to GitHub Actions. The importer converted 85% of the Jenkinsfile correctly but left `# TODO: manually migrate` comments on five steps that used a Jenkins-specific shared library. The team completed the migration by hand for those steps, using the importer's output as a starting point.

## 7. Technical demonstration

### 7.1 Linting a GitHub Actions workflow with actionlint

```bash
# Install actionlint (Linux/macOS)
brew install actionlint  # macOS
# or: go install github.com/rhysd/actionlint/cmd/actionlint@latest

# Lint all workflows in the repository
actionlint
# Expected output (no errors):
# (no output — actionlint is silent on success)

# With a deliberate error (referencing an undefined secret):
# Error output example:
# .github/workflows/ci.yml:42:17: undefined secret "NPM_TOKEN". ...
# .github/workflows/ci.yml:67:5: "needs" job "lint" is not defined in this workflow [job-needs]
```

### 7.2 Linting a GitLab CI/CD file via the API

```bash
# Validate .gitlab-ci.yml via the GitLab API (replace GROUP/PROJECT and TOKEN)
curl -s --header "PRIVATE-TOKEN: glpat-xxxx" \
  --header "Content-Type: application/json" \
  --data "$(jq -n --rawfile content .gitlab-ci.yml '{content: $content}')" \
  "https://gitlab.com/api/v4/projects/GROUP%2FPROJECT/ci/lint" \
  | jq '.valid, .errors'
# Expected (valid): true []
# Expected (invalid): false ["(root): stages is required"]
```

### 7.3 Diagnosing a silently skipped GitLab job

```bash
# Check the pipeline's skipped jobs via the API
curl -s --header "PRIVATE-TOKEN: glpat-xxxx" \
  "https://gitlab.com/api/v4/projects/GROUP%2FPROJECT/pipelines/PIPELINE_ID/jobs?scope[]=skipped" \
  | jq '.[].name'
# Expected: "lint" "unit-test"  ← these jobs were skipped, not failed

# Diagnose: add `when: always` temporarily to the rules block to confirm
# the condition is the problem
```

### 7.4 Fixing a YAML tab indentation error

```bash
# Detect tabs in a pipeline file
grep -Pn "\t" .github/workflows/ci.yml
# Expected output:
# 42:	  - run: npm ci   ← line 42 starts with a tab

# Fix: convert tabs to spaces
sed -i 's/\t/  /g' .github/workflows/ci.yml
# Or use your editor's "replace tabs with spaces" function
```

### 7.5 GitHub Actions Importer preview

```bash
# Install the GitHub CLI extension (requires gh CLI)
gh extension install github/gh-actions-importer

# Preview a Jenkins pipeline conversion (dry run, no files written)
gh actions-importer dry-run jenkins \
  --jenkins-instance-url http://jenkins:8080 \
  --source-file-path Jenkinsfile \
  --output-dir /tmp/migration-preview
# Expected: creates /tmp/migration-preview/Jenkinsfile.yml
# Check the file for # TODO comments marking unconverted steps
```

## 8. Hands-on lab

**Lab C11-LAB10 — Three pipelines, three silent failures**

Tier: saas-free | Cost: Free with own runners

The lab repository contains three pipeline files, each with a different class of silent failure:

1. A GitHub Actions workflow that never runs on pull requests (path filter too narrow).
2. A `.gitlab-ci.yml` where the `deploy` job is always skipped because the `rules:` condition references the wrong predefined variable.
3. A `bitbucket-pipelines.yml` with a tab indentation error on line 23 that causes the pipeline to fail to parse.

You will use `actionlint`, the GitLab CI Lint API and a YAML schema validator to find each fault without reading the YAML character by character, then fix all three.

See [`../labs/LAB10_Three_Pipelines_Three_Silent_Failures/README.md`](../labs/LAB10_Three_Pipelines_Three_Silent_Failures/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Workflow never runs on PRs | `on: push: branches: [main]` only; no `pull_request:` trigger | Add `on: pull_request:` trigger |
| GitLab job always skipped | `rules:` condition uses wrong variable name | Print `$CI_PIPELINE_SOURCE` in a test job; check predefined variables list |
| Azure pipeline uses wrong parameter value | Mixed `${{}}` (template) and `$()` (runtime) | Use `${{ parameters.name }}` for parameters; `$(variables.name)` for variables |
| YAML parse error with no useful line | Tab characters in indentation | Run `grep -Pn "\t"` on the file; convert tabs to spaces |
| Jenkins anchor `&common` causes error in GitHub Actions | GitHub Actions YAML parser rejects anchors | Expand anchors manually or use reusable workflows |
| `git describe --tags` fails in CI | Shallow clone (depth 1) | Set `fetch-depth: 0` in the checkout step |
| Migration importer converts 80%; rest is `# TODO` | Shared library calls or custom steps unsupported | Finish manually; use the importer output as scaffolding |
| Path filter excludes a file that should trigger the pipeline | Pattern too narrow or incorrect glob | Test patterns with `git ls-files` locally; use `**` for recursive match |

## 10. Best practices

1. **Lint before pushing.** `actionlint` for GitHub Actions catches undefined secrets, bad expression syntax and unreachable jobs before they cause CI failures. Run it in a pre-commit hook.
2. **Validate GitLab CI via the API** before merging pipeline changes. The lint API returns semantic errors (undefined stages, invalid `needs:` references) that the YAML parser alone will not catch.
3. **Install a YAML language server** in your editor with the pipeline's JSON Schema. VS Code + Red Hat YAML + the GitHub Actions schema catches most errors as you type.
4. **Test triggers explicitly.** Create a draft PR, push to a branch, push a tag. Verify the right pipeline ran. Do not assume a trigger works because the YAML looks correct.
5. **Use `when: always` temporarily** to debug a GitLab job that is always skipped. If it runs with `when: always`, the condition in `rules:` is the problem.
6. **Treat migration tooling as a head start, not a finished product.** GitHub Actions Importer, `gl-migrate`, and similar tools generate 70–90% complete YAML. Always review the output and test the pipeline.
7. **Document the platform-specific non-obvious behaviours** in a runbook: GitLab job deduplication rules, Azure template vs runtime expressions, Bitbucket artifact scope within parallel blocks.
8. **Set `GIT_DEPTH: 0`** (GitLab) or `fetch-depth: 0` (GitHub Actions) only where needed (version derivation, `git log` analysis). Shallow clones are faster for most jobs.

## 11. Knowledge check

1. A GitLab job has `rules: - if: '$CI_COMMIT_BRANCH == "main"'`. It never runs on the default branch of a GitLab.com project. What is the most likely cause, and how do you debug it?

2. A developer copies a `.gitlab-ci.yml` snippet that uses YAML anchors (`&default-job: ...`, `<<: *default-job`) into a GitHub Actions workflow. The workflow fails to parse. Why, and what is the fix?

3. What is the difference between `${{ parameters.deployEnv }}` and `$(parameters.deployEnv)` in an Azure Pipelines YAML file? When does each work?

4. A GitHub Actions workflow path filter is `paths: ['src/orders-api/**']`. A developer fixes a bug in `src/shared/logger.ts`. Will the workflow run? What should the developer do?

5. You run `actionlint` and see `undefined secret "NPM_TOKEN"`. What does this mean, and what are two valid ways to fix it?

6. A `bitbucket-pipelines.yml` fails to parse with `yaml.scanner.ScannerError`. You have checked the indentation visually and it looks correct. What tool would you use to find the actual problem?

7. GitHub Actions Importer converts a Jenkins pipeline and leaves `# TODO: manually migrate` comments on three steps. What do those comments indicate, and what should you do?

8. A GitLab pipeline's `deploy` job has `rules: - changes: ['infra/**']`. A developer pushes a change to `infra/main.tf` but the job is skipped. What else might cause this, beyond the file path not matching?

## 12. Practical assignment

The Brewbase repository has three pipeline files in the `migration-exercise/` directory:

1. `github-actions-ci.yml` — a GitHub Actions workflow that should run on pull requests against `main` but never does.
2. `.gitlab-ci-broken.yml` — a GitLab CI file where the `publish` job is always skipped even after a merge to `main`.
3. `bitbucket-pipelines-broken.yml` — a Bitbucket Pipelines file that fails to parse.

For each file:

1. Use the appropriate linting tool (`actionlint`, GitLab CI Lint API, YAML schema validator) to identify the fault.
2. Fix the fault without changing any behaviour other than what is broken.
3. Write a one-sentence explanation of the root cause in a comment at the top of the file.

Then, using the concept mapping table in section 4.1, translate the fixed GitHub Actions workflow to an equivalent GitLab CI/CD pipeline. Identify any constructs that have no direct equivalent and explain how you handled them.

## 13. Lesson summary

Pipelines fail in two distinct ways: they fail visibly (the job runs and returns a non-zero exit code) and they fail silently (the job is skipped or the pipeline is never created). Silent failures are harder to diagnose because there is no error message pointing to a cause.

The main sources of silent failure are YAML syntax errors (especially tabs and unquoted boolean keywords), expression evaluation mistakes (mixing Azure template and runtime expressions, using the wrong GitLab predefined variable), rules and filter conditions that never match, and path filters that exclude the files that changed.

The antidote is validation before pushing: `actionlint` for GitHub Actions, the GitLab CI Lint API, and schema-aware editors that catch errors as you type. For cross-platform work, the concept mapping table provides a starting point; migration tooling like GitHub Actions Importer produces a working draft for 70–90% of the pipeline and flags the rest for manual work.

## 14. Further learning

- [actionlint](https://github.com/rhysd/actionlint): GitHub Actions workflow linter; runs locally and in CI.
- [GitLab CI Lint API](https://docs.gitlab.com/ee/api/lint.html): REST endpoint for validating `.gitlab-ci.yml`.
- [GitHub Actions JSON Schema](https://json.schemastore.org/github-workflow.json): For use in VS Code's YAML extension.
- [GitHub Actions Importer](https://docs.github.com/en/actions/migrating-to-github-actions/using-github-actions-importer-to-automate-migrations): CLI tool for converting Jenkins, GitLab, Azure DevOps and Bitbucket pipelines.
- [Azure Pipelines expressions](https://learn.microsoft.com/en-us/azure/devops/pipelines/process/expressions): Template vs runtime expressions explained.
- [YAML specification](https://yaml.org/spec/1.2-old/spec.html): The authoritative reference for boolean parsing and anchor/merge key behaviour.
- [GitLab predefined CI/CD variables](https://docs.gitlab.com/ee/ci/variables/predefined_variables.html): Complete list of variables available in every job.
