---
id: C11-L08
course: C11
module: C11-M3
title: GitLab CI/CD for the React web front end
level: intermediate
type: hands-on
estimated_minutes: 180
prerequisites: [C11-L02, C11-L04]
environment: saas-free
cost: "Free on GitLab.com Free tier with own runner"
tools: ["Docker Engine with Compose v2", "A free GitLab.com account", "git", "Node.js 22"]
diagrams: []
labs: [C11-LAB08]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# GitLab CI/CD for the React web front end

## 1. Lesson introduction

The Brewbase course uses GitHub Actions as its primary CI/CD platform. But many teams run GitLab—on `gitlab.com` or self-managed—and the concepts from GitHub Actions do not map directly. A stage is not a job. A cache is not an artifact. A runner authentication token is not the same as a registration token (which was deprecated in GitLab 15.6 and removed in 17.0). Getting these wrong means a pipeline that never starts, or one that re-downloads 400 MB of dependencies on every run.

This lesson writes a production-quality `.gitlab-ci.yml` for the Brewbase React (Vite) front end: linting, unit tests with coverage, Playwright smoke tests, a Docker image pushed to the GitLab container registry, and a merge-request pipeline that does not run twice. Along the way it covers every GitLab-specific concept you need to avoid the most common mistakes.

**The problem this lesson solves:** writing correct, efficient GitLab CI/CD pipelines that use caches and artifacts intentionally and register runners without deprecated token flows.

## 2. Prerequisites

- [C11-L02 GitHub Actions fundamentals](L02_GitHub_Actions_Fundamentals.md): general CI/CD concepts—stages, jobs, triggers, secrets, artifacts. This lesson assumes you understand those concepts and focuses on how GitLab implements them differently.
- [C11-L04 Reproducible builds and container images in CI](L04_Reproducible_Builds_And_Container_Images_In_CI.md): Docker builds, multi-stage Dockerfiles.

**Self-check:**

1. In GitHub Actions, what is the difference between a `job` and a `step`? (A job is a unit of work that runs on a runner; a step is one command or action within a job.)
2. What is the purpose of `needs` in a GitHub Actions workflow? (It declares a direct dependency on another job, enabling a DAG instead of sequential stages.)
3. Why should you avoid using `:latest` as a base image tag in a CI pipeline? (It is not pinned; the image can change between runs, breaking reproducibility.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write a `.gitlab-ci.yml` with stages, jobs, `rules`, `needs` and artifacts for a React (Vite) application.
2. Register and run a self-hosted GitLab Runner with the Docker executor using the current runner authentication-token workflow.
3. Build, lint and test a front end, then publish the static bundle and an NGINX image to the GitLab container registry.
4. Distinguish GitLab caches from artifacts and use each correctly.

## 4. Conceptual explanation

### 4.1 GitLab CI/CD key concepts

| Concept | GitLab term | GitHub Actions equivalent |
|---|---|---|
| The pipeline definition file | `.gitlab-ci.yml` | `.github/workflows/*.yml` |
| A grouping of jobs that run in order | stage | (no direct equivalent; use needs) |
| A unit of work | job | job |
| A command inside a job | script line | step (run:) |
| What runs jobs | runner | runner |
| A file passed between jobs | artifact | artifact |
| A cached directory (not passed) | cache | cache |
| Predefined environment data | predefined variables | contexts |
| A secret value | CI/CD variable (masked) | secret |
| A file-type secret | CI/CD variable (file type) | secret + tmp file workaround |

### 4.2 Stages vs needs (DAG)

By default, GitLab executes stages sequentially: all jobs in `stage: build` finish before any job in `stage: test` starts. This is the sequential pipeline model.

`needs:` overrides this with a **directed acyclic graph (DAG)**. A job with `needs: [lint]` starts as soon as `lint` finishes, regardless of what stage the two jobs are in. This is the same as `needs:` in GitHub Actions.

```yaml
# Sequential (stages only):
# build ──► lint ──► test ──► publish
# Every stage waits for the previous

# DAG (needs):
# build ──► test ──► publish
#      └──► lint ─────────────► (lint does not block test)
```

For large pipelines, `needs:` almost always produces a faster pipeline than stages alone.

### 4.3 Caches vs artifacts

| Property | Cache | Artifact |
|---|---|---|
| Purpose | Speed up jobs by reusing computed data | Pass files between jobs |
| Scope | Per runner (or keyed globally) | Per pipeline run |
| When used | Downloading dependencies (`node_modules`) | Build output (`dist/`), test reports |
| Persistence | Survives between pipeline runs | Deleted after the pipeline expires |
| Downloadable in UI | No (runner-local or object storage) | Yes |
| Required for `needs:` file passing | No | Yes |

**Rule of thumb:** `node_modules` and pip wheels → cache. `dist/` and JUnit XML → artifacts.

### 4.4 Rules vs only/except

`only:` and `except:` are the legacy way to control when a job runs. They are not expressive enough for modern pipelines (no access to merge request variables, no complex conditions) and GitLab recommends against them for new pipelines. Use `rules:` instead.

```yaml
# Legacy (avoid):
only:
  - main
  - merge_requests

# Modern (preferred):
rules:
  - if: '$CI_PIPELINE_SOURCE == "merge_request_event"'
  - if: '$CI_COMMIT_BRANCH == "main"'
```

**Avoiding duplicate pipelines:** Without rules, a push to a branch with an open merge request triggers both a branch pipeline and a merge request pipeline. Use the standard pattern:

```yaml
rules:
  - if: '$CI_PIPELINE_SOURCE == "merge_request_event"'
  - if: '$CI_COMMIT_BRANCH && $CI_OPEN_MERGE_REQUESTS'
    when: never
  - if: '$CI_COMMIT_BRANCH'
```

### 4.5 Runner authentication tokens (not registration tokens)

Before GitLab 15.6, registering a runner used a **registration token** visible in the project or group settings. That approach is deprecated (removed in 17.0) because one leaked token let anyone register a malicious runner.

The current workflow:

1. Create a runner in the GitLab UI (project → Settings → CI/CD → Runners → New project runner).
2. GitLab generates a **runner authentication token** (starts with `glrt-`).
3. Run `gitlab-runner register` with that token.
4. The runner authenticates to GitLab using this token; it is never shown again.

```bash
gitlab-runner register \
  --url https://gitlab.com \
  --token glrt-xxxxxxxxxxxxxxxxxxxx \
  --executor docker \
  --docker-image alpine:3.20 \
  --description "brewbase-docker-runner" \
  --non-interactive
```

### Key terms

| Term | Definition |
|---|---|
| `.gitlab-ci.yml` | The pipeline definition file, committed at the repository root |
| Stage | A named phase; all jobs in a stage run in parallel, stages run sequentially |
| `needs:` | Declares a direct job dependency, enabling a DAG and skipping stage order |
| Cache | A directory stored and restored by the runner to speed up jobs across runs |
| Artifact | A file or directory produced by a job and passed to downstream jobs or the UI |
| `CI_JOB_TOKEN` | A short-lived token GitLab injects into every job; used to authenticate to the registry |
| Predefined variable | A variable GitLab injects automatically (`CI_COMMIT_SHA`, `CI_REGISTRY_IMAGE`, etc.) |
| Runner authentication token | The `glrt-` prefixed token used to register a runner (replaces registration tokens) |

## 5. Architecture and working principles

```mermaid
graph LR
    subgraph "GitLab.com"
        REPO[Git repository]
        REG[Container registry\nregistry.gitlab.com/group/project]
        COORD[GitLab CI coordinator]
    end

    subgraph "Self-hosted runner (Docker executor)"
        RUNNER[gitlab-runner daemon]
        subgraph "Per-job container"
            NODE[node:22-alpine]
        end
    end

    PUSH[git push] -->|triggers| COORD
    COORD -->|assigns job| RUNNER
    RUNNER -->|spawns| NODE
    NODE -->|npm ci, vite build, vitest| LINT_TEST[lint + test + build]
    LINT_TEST -->|artifact: dist/| DOCKER_JOB[docker build + push]
    DOCKER_JOB -->|CI_JOB_TOKEN| REG
```

**Cache flow:** The runner checks its cache for the key `npm-${CI_COMMIT_REF_SLUG}-${hash(package-lock.json)}`. On a hit, it extracts `node_modules/` before running `npm ci`. On a miss, `npm ci` downloads from npm and the runner stores the new cache after the job.

## 6. Real-world engineering examples

**Case 1 — Duplicate pipelines:** A team pushed to a feature branch with an open MR and found two pipelines running: one for the branch push and one for the MR. This doubled their runner usage and confused developers. After adding the deduplication `rules:` pattern, only the MR pipeline ran.

**Case 2 — Runner registration token leak:** A team committed their `.gitlab-ci.yml` with a hardcoded `RUNNER_REGISTRATION_TOKEN` in a comment. A bot found it via GitHub (the repo was mirrored), registered 50 malicious runners, and used them to mine cryptocurrency. After migrating to runner authentication tokens, the token is generated per runner and never stored in the repository.

**Case 3 — Cache pollution:** A team cached `node_modules/` with a static key. After a dependency upgrade, CI still used the old `node_modules/` from the cache, and the build succeeded but the bundle contained the old version. Adding `hashFiles('**/package-lock.json')` to the key fixed the pollution.

**Case 4 — `CI_JOB_TOKEN` for registry auth:** A team used a personal access token for Docker registry auth in CI. When the developer left, the pipeline broke. Switching to `$CI_JOB_TOKEN` with `docker login -u $CI_REGISTRY_USER -p $CI_JOB_TOKEN $CI_REGISTRY` meant auth was automatic, job-scoped and never tied to a person.

## 7. Technical demonstration

### 7.1 Minimal .gitlab-ci.yml with stages and cache

```yaml
# .gitlab-ci.yml
stages:
  - build
  - test
  - publish

default:
  image: node:22-alpine

cache:
  key:
    files:
      - web/package-lock.json
    prefix: npm
  paths:
    - web/node_modules/

install:
  stage: build
  script:
    - cd web && npm ci
  artifacts:
    paths:
      - web/node_modules/
    expire_in: 1h
```

### 7.2 Adding lint and unit tests with JUnit reports

```yaml
lint:
  stage: test
  needs: [install]
  script:
    - cd web && npm run lint
  rules:
    - if: '$CI_PIPELINE_SOURCE == "merge_request_event"'
    - if: '$CI_COMMIT_BRANCH && $CI_OPEN_MERGE_REQUESTS'
      when: never
    - if: '$CI_COMMIT_BRANCH'

unit-test:
  stage: test
  needs: [install]
  script:
    - cd web && npm run test:ci -- --reporter=junit --outputFile=junit.xml
  artifacts:
    when: always
    reports:
      junit: web/junit.xml
    expire_in: 1 week
```

### 7.3 Building and pushing the Docker image

```yaml
build-image:
  stage: publish
  image: docker:27
  services:
    - docker:27-dind
  needs: [lint, unit-test]
  variables:
    DOCKER_BUILDKIT: "1"
    IMAGE: $CI_REGISTRY_IMAGE/web:$CI_COMMIT_SHA
  script:
    - docker login -u $CI_REGISTRY_USER -p $CI_JOB_TOKEN $CI_REGISTRY
    - docker build -t $IMAGE ./web
    - docker push $IMAGE
    - |
      if [ "$CI_COMMIT_BRANCH" = "main" ]; then
        docker tag $IMAGE $CI_REGISTRY_IMAGE/web:latest
        docker push $CI_REGISTRY_IMAGE/web:latest
      fi
  rules:
    - if: '$CI_PIPELINE_SOURCE == "merge_request_event"'
    - if: '$CI_COMMIT_BRANCH'
```

### 7.4 Registering a runner with the authentication token

```bash
# 1. In GitLab UI: project → Settings → CI/CD → Runners → New project runner
#    Copy the glrt-... token shown once.

# 2. Register using gitlab-runner (running in Docker for simplicity)
docker run --rm -v /srv/gitlab-runner/config:/etc/gitlab-runner \
  gitlab/gitlab-runner:v17.5.0 register \
  --url https://gitlab.com \
  --token glrt-REPLACE_WITH_REAL_TOKEN \
  --executor docker \
  --docker-image node:22-alpine \
  --docker-volumes /var/run/docker.sock:/var/run/docker.sock \
  --description "brewbase-local-runner" \
  --non-interactive
# Expected: Runner registered successfully.

# 3. Start the runner
docker run -d --name gitlab-runner \
  -v /srv/gitlab-runner/config:/etc/gitlab-runner \
  -v /var/run/docker.sock:/var/run/docker.sock \
  gitlab/gitlab-runner:v17.5.0
# Expected: container ID
```

### 7.5 Playwright smoke test after the Docker build

```yaml
smoke-test:
  stage: publish
  image: mcr.microsoft.com/playwright:v1.48.0-jammy
  needs: [build-image]
  variables:
    WEB_IMAGE: $CI_REGISTRY_IMAGE/web:$CI_COMMIT_SHA
  script:
    - docker login -u $CI_REGISTRY_USER -p $CI_JOB_TOKEN $CI_REGISTRY
    - docker run -d -p 8080:80 --name web $WEB_IMAGE
    - npx playwright test --reporter=junit > playwright-results.xml
    - docker stop web
  artifacts:
    when: always
    reports:
      junit: playwright-results.xml
```

## 8. Hands-on lab

**Lab C11-LAB08 — React pipeline on GitLab with a local runner**

Tier: saas-free | Cost: Free on GitLab.com Free tier with own runner

In this lab you:

1. Fork the Brewbase repository to your GitLab.com account.
2. Register a self-hosted GitLab Runner on your machine using the runner authentication token workflow.
3. Write the complete `.gitlab-ci.yml` for the `web` service: install, lint, unit test, Docker build and push to the GitLab container registry.
4. Open a merge request and confirm the MR pipeline runs; confirm the branch pipeline does not run a duplicate.
5. Add a masked CI/CD variable and use it in a job step.

See [`../labs/LAB08_React_Pipeline_On_GitLab_With_A_Local_Runner/README.md`](../labs/LAB08_React_Pipeline_On_GitLab_With_A_Local_Runner/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Pipeline never starts after `git push` | No runner is registered or no runner matches the job's tags | Register a runner; check `tags:` in the job against runner tags |
| Duplicate pipelines on every push | Missing deduplication rules on MR pipelines | Add `when: never` rule for branches with open MRs |
| `node_modules` re-downloaded every run | Cache key is static (no lockfile hash) | Use `key.files: [package-lock.json]` |
| `artifact not found` in downstream job | Upstream job did not produce the artifact path | Check the `paths:` under `artifacts:` in the upstream job |
| `needs:` job not found | Job referenced by `needs:` is in a later stage | With `needs:`, stages are advisory; ensure the referenced job name is spelled correctly |
| `401 Unauthorized` pushing to registry | Using a PAT that has expired | Use `$CI_JOB_TOKEN` with `$CI_REGISTRY_USER` and `$CI_REGISTRY` |
| Runner registered but jobs stay `pending` | Runner is `paused` or `offline` | Check runner status in GitLab UI; ensure `gitlab-runner run` is running |
| `registration token` rejected | Using the deprecated flow on GitLab 17+ | Create a runner in the UI; use the `glrt-` authentication token |

## 10. Best practices

1. **Use `rules:` not `only:/except:`** for all job triggering logic. `rules:` supports expressions, variables and complex conditions.
2. **Prevent duplicate pipelines** with the three-rule deduplication pattern on every job that should run on MRs.
3. **Key caches by lockfile hash**, not just branch name. A static key means you restore stale `node_modules` after a dependency change.
4. **Use `CI_JOB_TOKEN` for registry auth**, not a personal access token. It is job-scoped, auto-generated and never stored.
5. **Set `artifacts.expire_in`** on every artifact. Without it, artifacts accumulate indefinitely and consume storage.
6. **Tag runners and jobs** when you have mixed runner capabilities (e.g., `docker`, `gpu`, `windows`). An untagged job can run on any runner.
7. **Use `needs:` for all jobs after the first stage** to get a DAG and reduce pipeline duration.
8. **Store the runner authentication token nowhere.** Use it once during `gitlab-runner register`. After that, the token is in `/etc/gitlab-runner/config.toml` on the runner machine only.

## 11. Knowledge check

1. In a GitLab pipeline with three stages (`build`, `test`, `publish`), two `test` jobs run in parallel. A `publish` job needs only the first test job's output. Without `needs:`, how long does the publish job wait?

2. What is the difference between a GitLab cache and a GitLab artifact? Give one example use case for each.

3. A developer adds `only: [main]` to a job. A colleague says they should use `rules:` instead. Why?

4. You register a runner with a registration token on GitLab 17.0. The registration command fails. Why?

5. A job pushes to the GitLab container registry with `docker login -u $CI_REGISTRY_USER -p $CI_JOB_TOKEN $CI_REGISTRY`. After the job succeeds, a developer runs the same `docker login` command on their laptop with the same `CI_JOB_TOKEN` value from the log. It fails. Why?

6. Your `.gitlab-ci.yml` has a job with `needs: [lint, unit-test]`. Both `lint` and `unit-test` are in the `test` stage. The `publish` job is in the `publish` stage. Does `needs:` allow `publish` to start before the `test` stage is complete? Explain.

7. A `node_modules` cache hit should save 90 seconds of `npm ci`. After adding caching, runs are still slow. What would you check?

8. Write the `rules:` block that runs a job on merge request pipelines and on direct pushes to `main`, but never on other branch pipelines.

## 12. Practical assignment

The Brewbase `web` service uses Vite and Vitest. Its source is in `web/`.

1. Write a complete `.gitlab-ci.yml` with the following jobs:
   - `install`: runs `npm ci`, caches `node_modules` keyed by `package-lock.json`.
   - `lint`: runs ESLint; uses `needs: [install]`; produces no artifacts.
   - `test`: runs Vitest in CI mode with a JUnit XML reporter; uses `needs: [install]`; uploads the JUnit report as an artifact.
   - `build`: runs `vite build`; uses `needs: [install]`; uploads `dist/` as an artifact.
   - `publish-image`: builds the NGINX Docker image, pushes to `$CI_REGISTRY_IMAGE/web:$CI_COMMIT_SHA`; uses `needs: [lint, test, build]`.
2. Apply deduplication rules so the pipeline does not run twice on a push with an open MR.
3. Register a self-hosted runner on your machine and confirm the pipeline runs end to end.
4. Push a commit that introduces an ESLint error and confirm the `lint` job fails without running `publish-image`.

## 13. Lesson summary

GitLab CI/CD uses the same conceptual model as GitHub Actions—jobs, runners, secrets, artifacts—but implements it differently. Stages provide sequential ordering without `needs:`; `needs:` enables a DAG that cuts pipeline time by letting independent jobs run in parallel. Caches speed up jobs by reusing computed data across runs; artifacts pass files between jobs within a run. The two are frequently confused, with expensive consequences.

Runner registration now uses authentication tokens (starting with `glrt-`) generated in the UI, replacing the deprecated registration token flow removed in GitLab 17.0.

`CI_JOB_TOKEN` is the right credential for registry operations in CI: it is job-scoped, automatically injected and never stored in a secret. Using `rules:` over `only:/except:` gives full control over when jobs run, including the deduplication pattern that prevents duplicate MR and branch pipelines.

## 14. Further learning

- [GitLab CI/CD documentation](https://docs.gitlab.com/ee/ci/): `.gitlab-ci.yml` reference, variables, runners.
- [GitLab Runner documentation](https://docs.gitlab.com/runner/): Registration, executors, caching, Docker-in-Docker.
- [GitLab container registry](https://docs.gitlab.com/ee/user/packages/container_registry/): `CI_JOB_TOKEN` authentication, cleanup policies.
- [GitLab CI/CD YAML reference](https://docs.gitlab.com/ee/ci/yaml/): Complete keyword reference including `rules:`, `needs:`, `cache:`, `artifacts:`.
- [Runner authentication tokens](https://docs.gitlab.com/ee/ci/runners/new_creation_workflow.html): The current registration workflow and migration from registration tokens.
- [Vitest JUnit reporter](https://vitest.dev/guide/reporters.html#junit-reporter): Generating JUnit XML for GitLab test reports.
