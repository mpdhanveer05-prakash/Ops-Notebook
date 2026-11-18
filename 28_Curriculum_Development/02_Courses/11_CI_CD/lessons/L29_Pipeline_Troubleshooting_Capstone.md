---
id: C11-L29
course: C11
module: C11-M7
title: Pipeline troubleshooting capstone
level: advanced
type: hands-on
estimated_minutes: 180
prerequisites: [C11-L07, C11-L10, C11-L14, C11-L24, C11-L27]
environment: local-containers
cost: "Free (local Jenkins, Gitea and Nexus stack plus free-tier hosted projects)."
tools: ["GitHub Actions", "GitLab CI", "Jenkins", "Azure Pipelines", "Gitea", "Nexus", "Docker Compose", "git, bash", "jq", "curl"]
diagrams: []
labs: [C11-LAB29]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Pipeline troubleshooting capstone

## 1. Lesson introduction

A Monday morning. The deploy pipeline for `inventory-api` has been red since Friday. The on-call engineer who investigated left a note: "something changed, works locally". The Jenkins build for `worker` is hanging. The GitHub Actions run for `orders-api` fails with a 403 that nobody saw before. The GitLab CI job for `frontend` passes but the image is never pushed. And a new Azure Pipelines agent refuses to pick up jobs.

None of these has an obvious single cause. Each requires a method: not random clicking, but a disciplined sequence of questions. This lesson teaches that method and applies it to twelve representative pipeline failures drawn from the five CI tools in this course.

**The problem this lesson solves:** diagnosing unfamiliar pipeline failures quickly and writing concise prevention actions that a team would accept and act on.

## 2. Prerequisites

- C11-L07: GitLab CI pipeline syntax, variables, runners and troubleshooting.
- C11-L10: Bitbucket Pipelines and cross-platform concepts.
- C11-L14: Operating and troubleshooting Jenkins (controller, agents, logs, thread dumps).
- C11-L24: Troubleshooting deployments (deployment-specific failures, health checks, rollback).
- C11-L27: Pipeline optimisation (runner sizing, cache failures, timing analysis).
- Access to the lab environment: local Docker stack with Jenkins, Gitea and Nexus; free-tier accounts on GitHub, GitLab and Azure DevOps.

**Self-check:**

1. Where does a GitHub Actions runner write its debug log? (Under `RUNNER_DIAG_LOGS_DIR`, typically `/home/runner/runners/<version>/_diag/`; also published as an artifact when `ACTIONS_RUNNER_DEBUG=true`.)
2. What does `CI_DEBUG_TRACE: true` expose in GitLab CI? (Every shell command and its output, including environment variables; masks are bypassed for some variable forms. Use with extreme caution; never in production pipelines.)
3. What is a Java thread dump and when do you need one? (A snapshot of every thread's current stack trace in a JVM; useful when Jenkins is hung or slow; obtained with `kill -3 <pid>` or `jstack`.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose unfamiliar pipeline failures across five CI tools under time pressure using a consistent method.
2. Distinguish platform changes (retired runtimes, runner images, Java baselines, rate limits) from code faults.
3. Collect evidence from logs, runner diagnostics and tool debug modes without leaking secrets.
4. Write concise incident notes with prevention actions that a team would accept.

## 4. Conceptual explanation

### 4.1 The troubleshooting method

A consistent method works across all CI tools because it separates evidence collection from hypothesis generation.

**Seven steps:**

| Step | Question | Output |
|---|---|---|
| 1. Symptom | What exactly failed? Error message, exit code, stage name, step name. | The precise failure |
| 2. Scope | First failure? Same branch? Same runner? Same time? | Blast radius |
| 3. Change | What changed since the last green run? Code, config, platform, dependencies. | Candidate causes |
| 4. Evidence | Collect logs, diagnostics, environment. No hypothesis yet. | Raw data |
| 5. Hypothesis | What single change explains all the evidence? | A testable cause |
| 6. Test | Make one change to test the hypothesis; re-run. | Confirmation or refutation |
| 7. Fix and prevent | Fix the root cause; write a prevention action. | A closed incident |

The discipline is in steps 3 and 4: collect before hypothesising. Engineers who skip to step 5 fix the wrong thing and waste time. Step 7 is where the team learns: a "prevention action" is a specific, assignable change (add a pinned version, add a check to the pipeline, update a runbook) not a vague intention ("be more careful").

### 4.2 Debug modes and their caveats

**GitHub Actions: `ACTIONS_RUNNER_DEBUG` and `ACTIONS_STEP_DEBUG`**

Setting `ACTIONS_RUNNER_DEBUG=true` as a repository secret or via the UI publishes a debug log artifact that includes every environment variable set in the job. This is a secrets-exposure risk (C11-L19). Use it only on a throwaway branch, in a job with no production secrets. `ACTIONS_STEP_DEBUG=true` adds `::debug::` output to the step log without publishing a separate artifact; it is safer for most cases.

```bash
# Enable step debug for a single run via gh CLI
gh workflow run ci.yml --repo myorg/brewbase -f debug=true
# Or set as a repository variable temporarily, not as a secret
```

**GitLab CI: `CI_DEBUG_TRACE`**

```yaml
variables:
  CI_DEBUG_TRACE: "true"
```

Enables `set -x` equivalent: every shell command and its expanded arguments are printed. Variable masking applies to known secret patterns, but multi-line secrets or secrets in compound expressions may not be masked. Never set globally; use at the job level and remove after diagnosis. GitLab warns that some masked variable patterns are bypassed with `CI_DEBUG_TRACE`.

**Jenkins: log level and thread dumps**

Increase log level for a specific subsystem: Manage Jenkins > System Log > Add logger > set logger name (e.g. `hudson.plugins.git`) to `FINE` or `ALL`. Retrieve a thread dump: `System Information > Thread Dump`, or `kill -3 $(pgrep -f jenkins.war)`. Thread dumps are essential for hung jobs: they show which thread is blocked and on what lock.

**Azure Pipelines: `System.Debug`**

Set `System.Debug: true` as a pipeline variable (not a secret) or at queue time. This enables verbose logging for all tasks. The debug flag is designed to be safe for secrets (Azure redacts them), but always check the log for unexpected exposure.

### 4.3 Platform changes: the silent category

Platform changes are failures that are not caused by any change in the repository. They are the hardest to diagnose because the engineer's first instinct is to look at the last commit. Common platform changes:

**Retired GitHub Actions runner images.** GitHub removes Ubuntu 20.04 (`ubuntu-20.04`) runner images on a published schedule. A workflow that specifies `runs-on: ubuntu-20.04` after the retirement date fails immediately with "No runner matching the specified labels". The fix is to update to `ubuntu-24.04` (or `ubuntu-latest`, which is not recommended for production pipelines because it changes without warning). Check GitHub's deprecation blog for the schedule.

**Retired actions versions.** `actions/upload-artifact@v2` and `actions/cache@v2` were retired in 2024. Workflows still referencing them fail with "This request was blocked because we have detected a deprecated usage of Actions runtime v2 tokens". Update to `v4`. Pin to a specific version (`actions/checkout@v4.1.7`) rather than a major version tag for reproducibility.

**Jenkins Java baseline changes.** Jenkins requires a minimum Java version that advances with LTS releases. As of 2026-11-18, Jenkins LTS (2.504.x) requires Java 17 or Java 21; Java 11 is no longer supported. An agent running Java 11 connects but then fails to execute certain steps with an `UnsupportedClassVersionError`. The controller's `java.version` system property shows what the controller runs; the agent's log shows what the agent runs.

**Registry pull limits.** Docker Hub enforces rate limits for unauthenticated pulls: 100 pulls per 6 hours for anonymous users, 200 for authenticated free users, unlimited for paid plans. A CI job that pulls `node:22-alpine` as `FROM` without registry authentication will start failing with `toomanyrequests` after a team scales up its runner fleet. Mitigation: authenticate to Docker Hub in every pull step, use a local mirror (Nexus as a pull-through cache, C11-L06), or use a public alternative registry that does not rate-limit.

**Authentication expiry.** A service connection in Azure Pipelines or a GitHub Actions integration PAT has a fixed expiry. When it expires, the jobs that use it fail with 401. These are easy to confuse with permission changes. Check the expiry date of the credential in the portal before looking for a code change.

### 4.4 Permissions: 403s and protected variable access

**GitHub Actions 403.** The `GITHUB_TOKEN` has specific permissions that depend on the event and the repository's default permissions setting. A `push` event to a repository with "Read repository contents and packages" as default gives `contents: read`; a step that tries to create a release (which requires `contents: write`) gets a 403. The fix: add `permissions:` to the job or workflow:

```yaml
permissions:
  contents: write
  packages: write
```

A 403 from a Docker registry action is not a `GITHUB_TOKEN` issue; it is a registry credential issue. Read the full error: 403 from GitHub's API has a different shape than 403 from a Docker registry.

**GitLab: protected variables on unprotected branches.** A variable marked "protected" in GitLab is available only on protected branches and tags. A developer on a feature branch triggers a job that needs `PROD_DB_URL` (a protected variable). The variable is empty (not an error; GitLab silently omits it). The job proceeds with an empty variable and fails at a later step with a confusing error. The fix: for non-production pipelines, use a non-protected variable with a dev value, or check `[ -z "$PROD_DB_URL" ] && echo "ERROR: PROD_DB_URL is empty" && exit 1` early in the job.

### 4.5 Timeouts, hung jobs and orphaned containers

**Job timeout.** Every CI tool has a job timeout. GitHub Actions: `timeout-minutes:` on the job (default 360 minutes). Azure Pipelines: `timeoutInMinutes:` on the job. Jenkins: the Build Timeout plugin. A job that never fails but also never succeeds is usually waiting on something: a hanging test, a process that ignores SIGTERM, or a resource that never becomes available.

**Hanging tests.** A test that opens a network socket to a service that is not running will block until the job timeout. Add `--timeout` to test runners: `jest --testTimeout=10000`, `pytest --timeout=30`. The pattern: a test suite that runs fine locally (the service is running) and hangs in CI (the service is not) is a timeout, not a test failure.

**Orphaned containers.** A job that crashes or is cancelled may leave containers running on the runner. The next job on the same non-ephemeral runner finds the port already bound and fails. Mitigation: use ephemeral runners (C11-L18), or add a cleanup step in `post:` / `always:` conditions:

```yaml
      - name: Stop compose services
        if: always()
        run: docker compose -f docker/compose.test.yml down -v
```

### 4.6 Flaky vs broken: reruns as evidence, not as a fix

A test that fails once and passes on rerun is **flaky**. A test that always fails is **broken**. The difference matters for diagnosis.

Engineers reach for "rerun failed jobs" as a first response to a red build. This is acceptable as a triage step (is this flaky?) but not as a fix. If a rerun passes, the original failure is evidence: collect the log before rerunning. If reruns are the team's normal response to failures, the pipeline's failure signal is degraded: the team stops trusting the red state.

**Evidence for distinguishing:**

| Observation | Likely cause |
|---|---|
| Fails on first run, passes on rerun, no code change | Flaky test or timing-sensitive test |
| Fails consistently on the same branch but passes on `main` | Code fault introduced by the branch |
| Fails on all runners, all branches, since a specific time | Platform change or external dependency change |
| Fails only on specific runner labels | Runner configuration or installed software version |

Prevention: add `--retries 1` only to test commands, not to entire jobs. Flag tests that require a rerun and fix them in the sprint.

### Key terms

| Term | Definition |
|---|---|
| `ACTIONS_RUNNER_DEBUG` | GitHub Actions variable that publishes a verbose debug log artifact; exposes environment variables |
| `CI_DEBUG_TRACE` | GitLab CI variable that enables `set -x` equivalent; variable masking may be bypassed |
| thread dump | A snapshot of all JVM thread stack traces; used to diagnose hung Jenkins processes |
| retired runner image | A CI-platform-managed runner OS image that has reached end of support and been removed |
| `GITHUB_TOKEN` permissions | Per-job permissions that control what the automatic token can do; must be declared explicitly for write actions |
| protected variable (GitLab) | A GitLab CI variable available only on protected branches or tags; silently absent elsewhere |
| flaky test | A test that sometimes passes and sometimes fails without any code change |
| orphaned container | A container left running on a non-ephemeral runner after a job crash or cancellation |

## 5. Architecture and working principles

```mermaid
%% C11-D16 Pipeline failure triage decision tree
flowchart TD
    SYMPTOM["1. Symptom\nExact error message\nExit code, stage, step"]
    SCOPE["2. Scope\nFirst failure?\nAll branches? All runners?"]
    CHANGE["3. Change\nLast green run?\nCode / config / platform?"]
    EVIDENCE["4. Evidence\nFull log\nRunner diagnostics\nDebug mode (safe)"]
    HYPOTHESIS["5. Hypothesis\nOne cause that explains all evidence"]
    TEST["6. Test\nOne change, one rerun"]
    FIX["7. Fix and prevent\nRoot cause fixed\nPrevention action assigned"]

    SYMPTOM --> SCOPE --> CHANGE --> EVIDENCE --> HYPOTHESIS --> TEST
    TEST -->|refuted| EVIDENCE
    TEST -->|confirmed| FIX
```

## 6. Real-world engineering examples

**The retired image.** A team came in on a Monday to find every workflow failing with "No hosted runners available matching label 'ubuntu-20.04'". The last commit was on Friday and had nothing to do with runners. Step 3 (Change) revealed that GitHub had removed `ubuntu-20.04` over the weekend on the published schedule that the team had not checked. The fix was a global find-and-replace of `ubuntu-20.04` with `ubuntu-24.04`. Prevention: a weekly automated check that runs `gh api /repos/actions/runner-images` and alerts on upcoming deprecations.

**The silent empty variable.** A GitLab CI deploy job failed with "connection refused" to a database, but the job showed no error about the variable. Step 4 revealed an early-exit check was missing. The engineer added `echo "DB_URL=$DB_URL"` and saw an empty value. The variable was protected; the branch was not protected. Prevention: add `[ -z "$VAR" ] && { echo "ERROR: $VAR is empty"; exit 1; }` at the top of every job that needs a protected variable, and test the check on a non-protected branch during development.

**The hanging integration test.** A Python integration test suite hung for 55 minutes (the job timeout) every time a new container failed to start. The engineer's first action was to add `--timeout=30` to the pytest command. The job now fails in 30 seconds with a clear `TimeoutExpired` message rather than hanging. Prevention: every integration test must have an explicit timeout; the CI pipeline must configure a job-level timeout shorter than the platform default.

## 7. Technical demonstration

**Scenario 1: 403 on GitHub Actions release creation**

Failing step:

```
Error: Resource not accessible by integration
HttpError: 403
```

Diagnosis:

```bash
# Check the workflow's permissions block
grep -A 5 "permissions:" .github/workflows/release.yml
# If absent, check repository Settings > Actions > Workflow permissions (default)
```

Fix:

```yaml
permissions:
  contents: write  # required for creating releases
  pull-requests: write  # required for release-please
```

**Scenario 2: GitLab masked variable not masked in log**

Symptom: a base64-encoded secret appears in the CI log.

Diagnosis:

```bash
# The job contains:
echo $ENCODED_SECRET  # base64 of the actual secret
# GitLab masks the original secret value, not the encoded form
```

Fix:

```yaml
variables:
  ENCODED_SECRET:
    value: "base64valueof secret"
    masked: true   # masks the encoded form
  ACTUAL_SECRET:
    value: "actualsecret"
    masked: true   # masks the original form
# Never echo either; this masks them if they appear
```

**Scenario 3: Jenkins agent uses wrong Java version**

Symptom: `UnsupportedClassVersionError: hudson/model/Messages has been compiled by a more recent version of the Java Runtime`

Diagnosis:

```bash
# On the agent node
java -version
# If Java 11: the Jenkins LTS controller requires Java 17+
# Check controller: Manage Jenkins > System Information > java.version
```

Fix: install Java 21 on the agent and configure the Jenkins agent service to use it:

```bash
update-alternatives --config java
# Select Java 21; restart the agent service
systemctl restart jenkins-agent
```

**Scenario 4: `actions/upload-artifact@v2` retired**

Symptom: `This request was blocked because we have detected a deprecated usage of Actions runtime v2 tokens`

Diagnosis:

```bash
grep -r "upload-artifact@v2\|cache@v2\|download-artifact@v2" .github/workflows/
```

Fix:

```bash
# Replace all occurrences
find .github/workflows -name "*.yml" -exec \
  sed -i 's/upload-artifact@v2/upload-artifact@v4/g; s/cache@v2/cache@v4/g; s/download-artifact@v2/download-artifact@v4/g' {} +
```

**Scenario 5: Docker Hub rate limit**

Symptom: `toomanyrequests: You have reached your pull rate limit.`

Diagnosis:

```bash
# Check the registry in the failing step's FROM or pull command
# Check the runner's Docker credentials
docker system info | grep -i username
```

Fix: add Docker Hub login to the workflow before any image pull, and configure Nexus as a pull-through cache for the team:

```yaml
      - name: Login to Docker Hub
        uses: docker/login-action@v3
        with:
          username: ${{ secrets.DOCKERHUB_USERNAME }}
          password: ${{ secrets.DOCKERHUB_TOKEN }}
```

**Writing an incident note:**

```
## Incident: orders-api pipeline red 2026-11-15 to 2026-11-18

**Symptom:** `upload-artifact` step fails with "deprecated Actions runtime v2 tokens"
**Scope:** all branches, since 2026-11-15 11:00 UTC
**Change:** GitHub retired actions runtime v2 on 2026-11-15 (published schedule)
**Root cause:** `.github/workflows/ci.yml` referenced `actions/upload-artifact@v2`
**Fix:** updated to `actions/upload-artifact@v4` in all workflows
**Prevention:** add a CI check (`actions/dependency-review-action` with a pinned version list)
  that alerts on action versions older than 6 months; assign to @platform-team by 2026-12-01
```

## 8. Hands-on lab

**C11-LAB29: The broken-pipeline bank**

Full instructions: `labs/LAB29_The_Broken_Pipeline_Bank/README.md`

**Overview.** The lab provides twelve pre-broken pipeline configurations across GitHub Actions, GitLab CI, Jenkins, Azure Pipelines and a local Gitea+Jenkins stack. Each scenario has a symptom description; you use the seven-step method to diagnose and fix it. For each scenario you write a brief incident note with the root cause and a prevention action. Scenarios include: retired runner image, retired action version, Jenkins Java version mismatch, Docker Hub rate limit, GitLab protected variable on unprotected branch, 403 from GITHUB_TOKEN, hanging integration test, orphaned container port conflict, authentication expiry, debug artifact with leaked secret, flaky test mistaken for a broken test, and Azure Pipelines agent offline after a network change.

**Tier:** local-containers. **Cost:** Free (local Jenkins, Gitea and Nexus stack; free-tier hosted accounts).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Step 3 (Change) finds nothing | The change was a platform event (image retirement, rate limit increase) not in the repository | Extend the search to the CI platform's status page and changelog |
| Debug mode exposes secrets | `ACTIONS_RUNNER_DEBUG=true` was set at repository level | Remove it immediately; rotate any exposed secrets; use `ACTIONS_STEP_DEBUG` for safer debugging |
| Rerunning the job fixes the problem | Flaky test or timing issue | Collect the original log before rerunning; mark the test as flaky; fix in the same sprint |
| `CI_DEBUG_TRACE` bypasses masking | Some GitLab variable forms are not masked with debug trace | Do not use `CI_DEBUG_TRACE` on jobs with production secrets; test in an isolated job with no secrets |
| Jenkins thread dump is empty | The JVM was not running when `kill -3` was sent, or the dump was written to stdout but redirected | Check `/var/log/jenkins/jenkins.log` and the wrapper's stdout file; use `jstack <pid>` as an alternative |
| Azure Pipelines agent offline after restart | The agent service was not configured to restart automatically | Run `./svc.sh install` and confirm `Restart=always` in the systemd unit |
| `GITHUB_TOKEN` 403 is confused with registry 403 | The error message does not say which resource failed | Read the full response body; `GITHUB_TOKEN` 403 cites a GitHub API URL; registry 403 cites a registry URL |

## 10. Best practices

1. **Collect before hypothesising.** Write down the symptom, scope and what changed before forming a theory. Teams that skip this step fix the wrong thing 40 % of the time.
2. **Keep the original log.** Before rerunning, download or copy the failing job's log. GitHub Actions deletes logs after 90 days; GitLab after 30 days.
3. **Enable debug mode safely.** Use `ACTIONS_STEP_DEBUG` over `ACTIONS_RUNNER_DEBUG`. Use a branch with no production secrets when enabling `CI_DEBUG_TRACE`. Always remove debug mode after diagnosis.
4. **Follow platform deprecation schedules.** Subscribe to the CI platform's changelog or blog. Add a quarterly review of action versions, runner images and Java baselines to the team calendar.
5. **Write prevention actions, not wishes.** "Be more careful" is not a prevention action. "Add `[ -z \"$VAR\" ] && exit 1` to the deploy script and add a lint check to the pipeline" is.
6. **Distinguish flaky from broken.** A rerun that passes is not a fix; it is evidence. File a flaky test issue immediately with the original log attached.
7. **Document hang debugging.** A runbook entry for "job is hanging, here is how to get a thread dump" saves 20 minutes the first time and 2 minutes every subsequent time.

## 11. Knowledge check

Answers are in `exercises/L29_answers.md`.

1. **(Multiple choice)** A GitHub Actions job fails with `Error: Resource not accessible by integration (403)` when creating a release. What is the most likely cause?
   a) The PAT has expired  b) The `contents: write` permission is missing from the job  c) The branch is protected  d) The Docker Hub rate limit was reached

2. **(Conceptual)** Describe the seven-step troubleshooting method. At which step does hypothesis formation begin, and why is it important to collect evidence before that step?

3. **(Scenario)** A GitLab CI deploy job fails with "connection refused" to the database. The variable `PROD_DB_URL` is a protected variable. The job is running on a feature branch. What is the likely cause, and what two changes fix it?

4. **(Practical)** Write the GitHub Actions YAML snippet that enables step-level debug output for a single job without exposing environment variables to a log artifact.

5. **(Scenario)** A Jenkins agent hangs on a build that normally takes 5 minutes. It has been running for 90 minutes. How do you collect evidence, and what is the first command you run?

6. **(Conceptual)** Distinguish a flaky test from a broken test. What is wrong with using "rerun failed jobs" as the standard response to a red build?

7. **(Practical)** Write the incident note for a pipeline failure caused by `actions/cache@v2` being retired, including symptom, scope, change, root cause, fix and prevention action.

8. **(Scenario)** Docker Hub returns `toomanyrequests` on a runner that has been pulling images for two years without issue. What changed, and what are two mitigations that do not require a Docker Hub paid plan?

## 12. Practical assignment

**Scenario.** You are the on-call engineer for the Brewbase platform. Five pipelines have failed since yesterday. You must diagnose each one, fix it and write an incident note.

**Requirements.** Complete **C11-LAB29** and in addition:

1. Diagnose and fix all twelve scenarios in the broken-pipeline bank using the seven-step method.
2. For each scenario, write a one-paragraph incident note covering: symptom, scope, change, root cause, fix and prevention action.
3. At least three scenarios require collecting evidence from debug mode (one per CI tool: GitHub Actions, GitLab CI, Jenkins). Show that you removed the debug flag after diagnosis.
4. Identify the two scenarios caused by platform changes rather than code or config changes.
5. Identify the one scenario that is a flaky test; show the evidence (original log) and write a flaky-test issue template.
6. For the Docker Hub rate limit scenario, configure Nexus as a pull-through cache for `docker.io` and update the affected workflow to pull through Nexus.
7. Write a team runbook section titled "Common CI failures and first steps" covering at least five of the twelve scenarios.
8. `bash check.sh` prints PASS for every check.

Acceptance: twelve incident notes; evidence of debug-mode diagnosis and cleanup; Nexus pull-through cache working; check script passes. Hints: `exercises/L29_hints.md`. Reference solution: `exercises/L29_solution.md`.

## 13. Lesson summary

- The seven-step method (symptom, scope, change, evidence, hypothesis, test, fix and prevent) works across all CI tools and reduces diagnosis time by preventing premature hypothesis formation.
- Debug modes (`ACTIONS_RUNNER_DEBUG`, `CI_DEBUG_TRACE`, Jenkins log levels, `System.Debug`) provide evidence but carry secrets-exposure risks; always remove them after diagnosis.
- Platform changes (retired images, retired actions, Java baseline changes, rate limits, authentication expiry) are a distinct failure category not caused by repository changes; check the platform's changelog at step 3.
- `GITHUB_TOKEN` 403s require declaring explicit permissions; GitLab protected variables are silently absent on non-protected branches; both need early-exit checks in the job.
- Timeouts and hung jobs require explicit timeout configuration at the test and job level; orphaned containers require cleanup steps in `always:` conditions.
- Reruns are a triage step, not a fix; a rerun that passes is evidence of a flaky test, not a resolution.
- Incident notes with specific prevention actions (not vague intentions) are the output that teams act on.

**Course complete.** You have covered the full CI/CD journey: pipeline anatomy, GitHub Actions, container images, testing, GitLab CI, Nexus, Jenkins, Azure Pipelines, CD environments, secrets and OIDC, release management, deployment strategies, database migrations, pipeline security, optimisation, and production-grade pipelines with automated rollback and DORA metrics.

## 14. Further learning

All optional.

- **GitHub Actions deprecation and retirement notices** (GitHub Blog): runner images, actions versions, token changes. https://github.blog/tag/github-actions/
- **GitLab CI/CD variable documentation** (GitLab): protected, masked, expanded variables and their caveats. https://docs.gitlab.com/ee/ci/variables/
- **Jenkins changelog and LTS baseline** (Jenkins project): Java requirements and LTS schedule. https://www.jenkins.io/changelog-stable/
- **Docker Hub rate limiting** (Docker): current limits, authentication, pull-through cache options. https://docs.docker.com/docker-hub/download-rate-limit/
- **OWASP CI/CD Security Top 10** (OWASP): CICD-SEC-8 (ungoverned usage of 3rd party services) and CICD-SEC-10 (insufficient logging and visibility). https://owasp.org/www-project-top-10-ci-cd-security-risks/
