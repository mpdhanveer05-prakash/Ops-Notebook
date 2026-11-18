---
id: C11-L07
course: C11
module: C11-M2
title: Diagnosing broken builds and artifact flows
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C11-L06]
environment: local-containers
cost: "Free"
tools: ["Docker Engine with Compose v2", "curl", "A text editor"]
diagrams: []
labs: [C11-LAB07]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Diagnosing broken builds and artifact flows

## 1. Lesson introduction

It is Monday morning. The nightly build for Brewbase is red. The error at the bottom of the log says `npm ERR! code ENOTFOUND`. Your first instinct is to re-run it. It fails again. You re-run it a third time. It still fails, but now it says `401 Unauthorized`. You ask a colleague; they say "it was green on Friday." Nothing in the codebase has changed.

The problem is not in the code. It is in the pipeline's interaction with its infrastructure: an artifact repository, a runner's cache, a credential that expired over the weekend. These failures feel mysterious because they are infrastructure failures dressed up as code failures, and the standard advice—"look at the bottom of the log"—makes them worse: the error at the bottom is often a consequence, not a cause.

This lesson teaches a systematic method for diagnosing any broken build, with extra depth on the class of failure that involves artifact repositories, registries, caches and credentials.

**The problem this lesson solves:** builds that fail for non-code reasons, and how to find the actual cause in under fifteen minutes.

## 2. Prerequisites

- [C11-L06 Artifact repositories with Nexus CE](L06_Artifact_Repositories_With_Nexus_Repository_Community_Edition.md): how hosted, proxy and group repositories work; tokens and anonymous access.

**Self-check:**

1. What HTTP status code does a Nexus group return when the caller's token has expired? (401 Unauthorized.)
2. What is the difference between a proxy repository and a hosted repository in Nexus? (Proxy caches upstream content; hosted stores artefacts you publish.)
3. If a runner's cache key never changes, what happens after the first successful build? (All subsequent builds use the stale cached copy, even if dependencies have changed.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Apply a systematic six-step method to any failed build: first error, scope, recent change, reproduce, fix, prevent.
2. Reproduce a CI failure locally using the same container image the runner used.
3. Diagnose authentication, registry, cache and lock-file faults between pipelines and an artifact repository.
4. Write a one-paragraph incident note that prevents the same failure from recurring.

## 4. Conceptual explanation

### 4.1 The diagnostic method

| Step | Question | Action |
|---|---|---|
| 1. First error | Where did the build *first* deviate from normal? | Scroll to the top of the failure, not the bottom; find the first red line |
| 2. Scope | Is this one job, one runner, one pipeline, or all pipelines everywhere? | Check other branches, other services, other runners |
| 3. Recent change | What changed since the last green build? | Commits, dependency updates, secrets rotation, runner upgrades, Nexus migrations |
| 4. Reproduce | Can you reproduce it locally in the same environment? | Pull the runner's image; run the failing command inside a container |
| 5. Fix | Apply the minimal fix that addresses the root cause | Do not add retries to mask flakiness; do not widen permissions to avoid 401s |
| 6. Prevent | Write a note; add a test, alert or documentation | A one-paragraph incident note is enough to prevent the same 2 AM call |

**Step 1 is the most important and the most ignored.** Build tools print cascading errors: `npm ERR! code ENOTFOUND` at the bottom is the consequence of `Error: connect ECONNREFUSED 127.0.0.1:8081` at line 47. The ECONNREFUSED tells you the problem; ENOTFOUND tells you the symptom.

### 4.2 Scope narrows the search space

| Scope | What it rules out | What it points to |
|---|---|---|
| One job in one pipeline | Runner hardware, network, secrets rotation (the job's runner/secrets differ from others) | Job-specific configuration: image, environment variables, cache key |
| All jobs in one pipeline | Shared resources for that pipeline | Branch-specific secret, branch protection rule, repository variable |
| All pipelines on one runner | The pipeline definitions | Runner environment: disk full, network broken, Docker daemon down |
| All pipelines everywhere | Pipeline definitions, one runner | Shared infrastructure: Nexus down, DNS broken, TLS cert expired |

### 4.3 Reproducing CI failures locally

The single most effective technique for diagnosing a CI failure is running the failing step inside the same Docker image the runner used:

```bash
# Pull the exact runner image
docker pull node:22-alpine

# Start a container with the same working conditions
docker run --rm -it \
  -e NPM_TOKEN="$NPM_TOKEN" \
  -v "$(pwd)":/workspace \
  -w /workspace \
  node:22-alpine sh

# Inside the container: run exactly what the CI step ran
npm ci --prefer-offline
```

If the failure reproduces locally, you have a reproducible bug and can iterate quickly. If it does not reproduce, the failure is environmental (runner network, secrets, disk space) and you need to look at the runner, not the code.

### 4.4 Artifact repository failures and their patterns

| HTTP status | What it usually means | Where to look |
|---|---|---|
| 401 Unauthorized | No credentials, wrong credentials, or expired token | Re-check the token in the CI secret; regenerate in Nexus UI |
| 403 Forbidden | Credentials are valid but lack permission for this operation | Check the user's role; add `nx-repository-view-FORMAT-REPO-read` privilege |
| 404 Not Found | Package/tag does not exist in the group | Check group member order; check if the package was cleaned up |
| 405 Method Not Allowed | Attempting to push to a proxy or group (read-only) | Push to the hosted repository, not the group |
| 429 Too Many Requests | Rate limit from upstream (Docker Hub, npm) | Check proxy cache: does it have the component? Increase cache TTL |
| 503 Service Unavailable | Nexus is starting or the upstream is down | Check Nexus health: `curl http://nexus:8081/service/rest/v1/status` |

### 4.5 Cache and lock-file faults

**Stale cache key:** If your cache key is `cache-{{ runner.os }}-npm` with no hash of the lockfile, the cache is never invalidated. `npm ci` will use the stale `node_modules` from the last successful run, even if `package-lock.json` changed. The fix: include `hashFiles('**/package-lock.json')` in the cache key.

**Lock-file drift:** A developer runs `npm install new-package` locally without committing the updated `package-lock.json`. CI runs `npm ci`, which enforces the lockfile, and fails. Locally it passes because `node_modules` already has the package. Fix: always commit lockfile changes together with `package.json` changes; CI should run `npm ci`, not `npm install`.

**Poisoned cache:** A bad build wrote corrupted files into the cache. Subsequent runs restore the cache, hit the same error, and appear to fail randomly. Fix: delete the cache entry (GitHub Actions: Settings → Caches; GitLab: CI/CD → Pipelines → Jobs → cache key) and let the next run rebuild it.

### Key terms

| Term | Definition |
|---|---|
| First error | The earliest line in a build log where the execution deviated from the happy path |
| Scope | The set of jobs, pipelines or runners that are failing vs. succeeding |
| Reproduce locally | Running the exact failing command inside the same container image on a developer machine |
| Lock-file drift | A mismatch between `package-lock.json` and `package.json`, or between the lockfile and actual installed versions |
| Cache poisoning | A corrupted cache entry that causes failures on every build that restores it |
| Incident note | A short written record of a build failure: what failed, why, how it was fixed and what prevents recurrence |

## 5. Architecture and working principles

```mermaid
%% C11-D04 Pipeline troubleshooting method (symptom to prevention)
flowchart TD
    A[Build fails] --> B{Step 1: Find first error}
    B --> C{Step 2: Scope}
    C -->|One job| D[Job-level: image, env, cache key]
    C -->|One runner| E[Runner-level: disk, network, Docker]
    C -->|All pipelines| F[Shared infra: Nexus, DNS, TLS cert]
    D & E & F --> G{Step 3: Recent change?}
    G -->|Yes| H[Examine the diff since last green build]
    G -->|No| I[Check infrastructure: token expiry, disk, upstream]
    H & I --> J{Step 4: Reproduce locally}
    J -->|Reproduces| K[Debug in the runner image; fix root cause]
    J -->|Does not reproduce| L[Infrastructure fault; check runner logs, Nexus health]
    K & L --> M[Step 5: Fix]
    M --> N[Step 6: Incident note + prevention]
```

## 6. Real-world engineering examples

**Case 1 — Expired token:** A team rotated all secrets on a Friday afternoon. The Nexus CI token was rotated in the secret manager but the GitHub Actions secret was not updated. The build was green Friday (tokens rotate; the old token was still valid for the cache TTL). Monday morning: `401 Unauthorized`. Scope: all jobs using Nexus. Recent change: secret rotation. Fix: update the GitHub secret. Prevention: add token expiry to the rotation checklist.

**Case 2 — Full blob store:** A Nexus instance with a 20 GB disk ran cleanup policies on the `snapshots` blob store. The cleanup policy was misconfigured to only clean components older than 365 days (not 90). The disk filled up. Nexus returned `503` on all proxy requests. CI output showed `npm ERR! network request failed`. First error: `503 Service Unavailable` at line 12. Prevention: add a Nexus disk alert at 80% usage.

**Case 3 — Wrong group member order:** An npm group had `npm-proxy` before `npm-hosted`. An internal scoped package `@brewbase/logger` existed only in `npm-hosted`. When the proxy checked `registry.npmjs.org`, it got a 404 and returned that to the group. The group returned 404 without checking hosted. Fix: reorder the group so `npm-hosted` is first. Prevention: document group member order in the Nexus runbook.

**Case 4 — Docker Hub 429:** A team's self-hosted runner had no Nexus Docker proxy. After a Docker Hub IP block, CI showed `toomanyrequests` in the Docker pull step. The team added a Docker proxy repository in Nexus and pointed the runner's daemon at it. Prevention: all base image pulls go through the Nexus Docker proxy.

## 7. Technical demonstration

### 7.1 Inspect the first error

```bash
# In GitHub Actions: use the full log view, not the summary
# In a terminal: pipe to grep for the first ERROR line
cat build.log | grep -n "ERROR\|error\|FAIL" | head -5
# Expected: shows the first occurrence with its line number
# Line 47: Error: connect ECONNREFUSED 127.0.0.1:8081
# Line 203: npm ERR! code ENOTFOUND  ← this is the consequence, not the cause
```

### 7.2 Check Nexus health

```bash
curl -s http://localhost:8081/service/rest/v1/status
# Expected (healthy): {"edition":"OSS","version":"3.76.0"}
# Expected (unhealthy): connection refused or HTTP 503
```

### 7.3 Diagnose a 401 from npm

```bash
# Test the token manually
curl -s -u "ci-user:$(cat ci-token.txt)" \
  http://localhost:8081/service/rest/v1/repositories
# Expected: 200 JSON list of repositories
# If 401: token is wrong or expired

# Check the encoded auth in .npmrc
node -e "console.log(Buffer.from('ci-user:badtoken','utf8').toString('base64'))"
# Compare this with the _auth value in .npmrc
```

### 7.4 Reproduce in the runner image

```bash
# Pull the exact image (from the job's `image:` or `runs-on:` container)
docker pull node:22-alpine

# Run with the same env, same files
docker run --rm -it \
  -e NPM_CONFIG_REGISTRY=http://localhost:8081/repository/npm-group/ \
  -v "$(pwd)":/workspace \
  --network host \
  -w /workspace \
  node:22-alpine \
  npm ci 2>&1 | head -30
# If it fails here: root cause is in the command or config
# If it succeeds: failure is in runner environment (network, secrets)
```

### 7.5 Check disk on the Nexus host

```bash
docker exec nexus df -h /nexus-data
# Expected:
# Filesystem      Size  Used Avail Use% Mounted on
# overlay          20G   18G  2.0G  90% /nexus-data
# If > 85%: cleanup policy or blob store expansion needed
```

## 8. Hands-on lab

**Lab C11-LAB07 — The build that only fails in CI**

Tier: local-containers | Cost: Free

A setup script breaks the LAB06 environment with three injected faults:

1. An expired Nexus CI token (the token is changed in Nexus but not in the environment variable).
2. Wrong group member order: the proxy appears before the hosted repo, breaking internal package resolution.
3. The blob store is filled to capacity, causing all proxy requests to return 503.

You will apply the six-step method to find and fix each fault, then write a one-paragraph incident note for each.

See [`../labs/LAB07_The_Build_That_Only_Fails_In_CI/README.md`](../labs/LAB07_The_Build_That_Only_Fails_In_CI/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Re-running a failed build to fix it | Masks intermittent infra faults; they recur | Find root cause; never re-run more than once before diagnosing |
| Blaming the code when nothing changed | Infrastructure failure (Nexus, DNS, disk) | Check scope; check infra health before reading the code |
| Widening permissions to fix a 403 | Grants excessive access as a workaround | Identify the specific missing privilege and add only that |
| Deleting and recreating the CI token | Does not update the CI secret; build still fails | Update the GitHub/GitLab secret with the new token value |
| Cache key with no hash | Cache is never invalidated; stale `node_modules` | Add `hashFiles('**/package-lock.json')` to the cache key |
| `npm install` instead of `npm ci` in CI | Does not enforce lockfile; version drift | Always use `npm ci` in CI |
| Incident note omits the prevention step | Same failure recurs in three months | Always write what prevents recurrence, not just what fixed it |

## 10. Best practices

1. **Read from the top.** The first error is the cause. Everything below it is consequence. Train yourself to scroll up before scrolling down.
2. **Scope before diagnosing.** A failure in all pipelines is an infrastructure problem, not a code problem. Do not read the diff until you have confirmed the scope.
3. **Reproduce in the same image.** A failure you cannot reproduce locally is an environmental failure. Reproduce it first, then fix it.
4. **Never add retries to mask flakiness.** Retries are a band-aid. Find the flaky step, quarantine the flaky test, and fix the root cause.
5. **Keep incident notes short and permanent.** One paragraph per incident in a runbook or wiki page. Future-you at 2 AM will thank present-you.
6. **Alert on disk and memory before they cause failures.** A Nexus instance at 90% disk is a build failure waiting to happen. Add a Prometheus alert at 80%.
7. **Document group member order.** It is not obvious that hosted must come before proxy. Add a comment to the Nexus setup script.
8. **Rotate tokens on a schedule.** Token expiry should not be a surprise. Set calendar reminders or use a secrets manager with auto-rotation.

## 11. Knowledge check

1. A build fails with `npm ERR! code ENOTFOUND registry.npmjs.org`. The `.npmrc` is set to point at Nexus. What is the first question you should ask?

2. All builds on runner `linux-02` are failing, but the same pipeline passes on `linux-01`. What does this tell you about scope, and what should you check on `linux-02`?

3. A developer says "I just need to re-run it; it's probably a flaky network." You have seen this error three times this week. What is the right response?

4. Describe the steps to reproduce a CI `npm ci` failure locally using the runner's Docker image.

5. A pipeline fails with `403 Forbidden` when pushing to the Nexus Docker hosted repository. The user can pull from the Docker group. What is the most likely cause, and what is the minimal fix?

6. After rotating all Nexus tokens on Friday, CI is green. The following Monday, CI fails with `401`. What most likely happened, and how do you prevent this next rotation cycle?

7. What is lock-file drift, and why does it cause failures in CI but not locally?

8. Write a two-sentence incident note template that captures: what failed, why it failed, how it was fixed, and what prevents recurrence.

## 12. Practical assignment

The Brewbase repository has a workflow that runs `npm ci` for `orders-api`. On a fresh clone, `npm ci` fails with `401 Unauthorized` against the Nexus group.

1. Apply the six-step diagnostic method. Write down your findings for each step.
2. Identify the root cause (hint: check the `.npmrc` and the Nexus CI user's token).
3. Fix the root cause without widening the CI user's permissions beyond what `npm ci` and `npm publish` require.
4. Confirm the fix by running `npm ci` inside `node:22-alpine` with the corrected environment.
5. Write a one-paragraph incident note: what failed, why, the fix, and what prevents it recurring.

## 13. Lesson summary

Build failures caused by infrastructure—expired tokens, full disks, wrong group member order, stale caches—are as common as failures caused by code bugs, but they feel more mysterious because the error messages are generic HTTP status codes rather than stack traces.

The six-step method (first error, scope, recent change, reproduce, fix, prevent) brings structure to the chaos. Scope is the most valuable early filter: a failure in all pipelines rules out every code change and points straight at shared infrastructure.

Reproducing in the runner's container image is the single most effective technique. If it reproduces there, you have a tractable bug. If it does not, you are dealing with an environmental fault.

Incident notes close the loop. Without them, the same 2 AM page recurs every three months when the token expires again.

## 14. Further learning

- [Google SRE book, Chapter 12: Effective Troubleshooting](https://sre.google/sre-book/effective-troubleshooting/): The industry-standard reference for systematic fault diagnosis.
- [GitHub Actions cache documentation](https://docs.github.com/en/actions/using-workflows/caching-dependencies-to-speed-up-workflows): Cache key strategies and invalidation.
- [Nexus Repository REST API](https://help.sonatype.com/en/rest-and-integration-api.html): Health check endpoint and system status.
- [npm ci vs npm install](https://docs.npmjs.com/cli/v10/commands/npm-ci): Why `npm ci` is the right choice for CI environments.
- [Docker Hub rate limits](https://docs.docker.com/docker-hub/download-rate-limit/): Current limits and how a pull-through cache eliminates them.
