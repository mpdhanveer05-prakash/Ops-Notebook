---
id: C11-L27
course: C11
module: C11-M8
title: Pipeline optimisation
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C11-L26]
environment: saas-free
cost: "Free on a public GitHub repository."
tools: ["A free GitHub account and a public practice repository", "GitHub Actions", "Docker Buildx", "Python 3"]
diagrams: []
labs: [C11-LAB27]
deprecations: [DEP-51]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Pipeline optimisation

## 1. Lesson introduction

The Brewbase monorepo pipeline takes 25 minutes. Nobody decided that; it grew. Every push builds and tests all four components, every job installs its dependencies from scratch, the Docker images rebuild every layer, and a developer who fixes a typo in the web front end waits for the .NET tests to run. Two pushes in a row run two full pipelines at once, and the first one is already obsolete.

A slow pipeline is not just irritating. It changes behaviour: people batch changes into bigger, riskier pull requests, stop waiting for results, rerun failures instead of reading them, and merge on red because "it is probably flaky". It also costs money (hosted minutes are billed or limited) and delays every release and every fix. Making a pipeline fast is therefore a reliability and safety measure as well as a convenience.

The trap is optimising by feel. Someone adds a cache, the run gets faster once, and nobody knows whether it helped, whether it ever hits, or what it costs when the cache is cold. This lesson teaches the opposite: **measure first, find the critical path, change one thing at a time, and justify each change with before-and-after data.**

**The problem this lesson solves:** reducing pipeline duration and cost with measured caching, parallelism and selective execution, without losing correctness.

## 2. Prerequisites

- C11-L26: the security stage you now need to fit into the budget.
- C11-L04 to C11-L08: CI pipelines for the four components and the basics of caching and artifacts.
- C12-L08 and C12-L09: Docker layer caching and Buildx; this lesson applies them in CI.

**Self-check:**

1. What does a Docker layer cache key on? (The instruction and the content of the files it copies, in order.)
2. What does `needs:` do in a workflow? (Declares that a job waits for others and can use their outputs.)
3. Why should a cache key include the hash of the lock file? (So the cache is replaced when dependencies change.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Measure pipeline duration, queue time, failure rate and cost, and find the critical path.
2. Apply dependency caching and container layer caching correctly in GitHub Actions, GitLab and Jenkins.
3. Parallelise work with matrices, DAGs and test sharding, and skip work with path filters in a monorepo.
4. Prevent wasted runs with concurrency groups and cancellation, and justify each optimisation with before/after data.

## 4. Conceptual explanation

### 4.1 What to measure

You cannot tune what you do not measure. Five numbers describe a pipeline's health.

| Metric | Definition | Why it matters |
|---|---|---|
| **Duration (wall-clock)** | Time from trigger to final result | What a developer waits for; compare the median and the slowest 5 percent (p95), not only the average |
| **Queue time** | Time a job waits for a runner | Shows runner shortage; invisible in the job's own duration |
| **Success rate and flaky rate** | Share of runs that pass; share that pass on rerun without a change | A flaky job wastes time and trains people to ignore red |
| **Work (job-minutes)** | Sum of every job's time | What you pay for; parallelism cuts duration but can raise work |
| **Cost per run** | Work multiplied by the price of the runner type, or the share of a free quota | Lets you compare a faster pipeline with a cheaper one |

Where the data comes from: the platform's run history (GitHub's Actions usage and run timings, GitLab's pipeline analytics, Jenkins' build history and plugins) and the API, which you can export to a spreadsheet. Measure the **same scenarios** before and after: a full run, a run where only one component changed, and a run with a cold cache and a warm one.

### 4.2 The critical path

A pipeline is a graph of jobs. If jobs run one after another, the duration is their sum. If some can run at once, the duration is the **critical path**: the longest chain of jobs that each must wait for the one before. Only work on the critical path shortens the run; speeding up a job that is not on it changes the bill but not the wait.

Example, from the lab's model (minutes are teaching assumptions): the baseline runs every step in one job, so the critical path is all 15 steps and the duration is 25 minutes. Split into per-component jobs that run in parallel and the critical path becomes the longest component chain, here the .NET service at 7 minutes. Improving the web job from 3 to 2 minutes would change nothing; improving the .NET chain would. The lab's `critical_path.py` computes this from a JSON description of the job graph, and the discipline is the same with real data: list the jobs, their durations and their `needs`, find the longest chain, attack it, then recompute because the critical path moves.

### 4.3 Dependency caches

Most of a CI run's time is spent fetching the same things again: npm packages, NuGet packages, Python wheels. A **cache** stores them between runs, keyed so that it is reused only when valid.

**GitHub Actions.** The `setup-node`, `setup-dotnet`, `setup-python` and other setup actions have a built-in `cache:` option that keys on the lock file. For anything else use `actions/cache` with an explicit key:

```yaml
- uses: actions/cache@<full SHA>   # v4
  with:
    path: ~/.cache/pip
    key: pip-${{ runner.os }}-${{ hashFiles('worker/requirements.txt') }}
    restore-keys: pip-${{ runner.os }}-
```

Version note: older cache action versions (v1 and v2) and `upload-artifact` v3 stopped working in 2025, which is why tutorials written before then fail on current runners; use v4 or newer (DEP-51).

Rules that keep caches correct: the key must include everything that changes the content (OS, tool version, lock file hash); `restore-keys` give a fallback to a similar older cache, which is fast but may be stale, so the install step must still run (it validates and tops up); cache what is expensive to fetch and cheap to store (package downloads), not what is cheap to rebuild; and never cache secrets or anything from an untrusted pull request that a trusted job might later restore (cache poisoning: cache entries are scoped by branch, and a default-branch cache can be read by pull-request runs, so treat caches as inputs). Platforms limit total cache size and evict old entries (GitHub's cache is limited per repository and evicts least recently used and unused entries; check the current limits), so a huge cache that churns is a slowdown.

**GitLab CI/CD** uses `cache:` with a key, for example `key: { files: [package-lock.json] }` so the key follows the lock file, and a `policy` (`pull` for jobs that only read, `pull-push` for the one that updates). **Jenkins** has no built-in cache: the usual approaches are a persistent agent workspace or a volume mounted at the package manager's cache directory, a shared artifact proxy (the Nexus Repository from C11-L06 acts as a package cache for npm, NuGet and PyPI, which helps every pipeline at once), or a plugin.

### 4.4 Container layer caches

A Docker build reuses an unchanged layer, but a CI runner starts with an empty Docker cache every time. The fix is to export the cache and import it on the next run. With BuildKit (C12-L09):

```yaml
- uses: docker/build-push-action@<full SHA>   # v6
  with:
    context: orders-api
    push: false
    tags: orders-api:ci
    cache-from: type=gha,scope=orders-api
    cache-to: type=gha,scope=orders-api,mode=max
```

`type=gha` stores the cache in the GitHub Actions cache service; `type=registry` stores it as an image in a registry, which also works from GitLab, Jenkins and local machines. `mode=max` exports the layers of every stage (useful for multi-stage builds), `mode=min` only the final image's layers. Dockerfile order matters more than any setting: copy the dependency manifest and install before copying the source, so a source change does not invalidate the install layer (C12-L08). Use a distinct `scope` per image so caches do not overwrite each other.

### 4.5 Parallelism: matrices, DAGs and sharding

**Matrix** strategies run the same job with different parameters (operating system, language version, shard number) as parallel jobs. **DAGs** (directed acyclic graphs) let jobs start as soon as their own dependencies finish instead of waiting for a whole stage: `needs:` in GitHub Actions and GitLab, nested `parallel` blocks in a Jenkinsfile. **Test sharding** splits one slow test job into N jobs that each run a slice of the tests: Jest has `--shard=i/N`, pytest has plugins such as `pytest-xdist` for processes within one job and split plugins across jobs, and .NET test projects can be split by project or filter.

Parallelism has costs. Each shard repeats setup (checkout, install, cache restore), so total work rises: with three shards of a 3-minute test job and 30 seconds of setup, wall-clock falls from 3 to about 1.5 minutes but the job-minutes grow from 3 to 4.5. Sharding pays when the test time dominates setup, and when your runners are not the bottleneck: if only two runners are free, six jobs queue and nothing is gained (this is why queue time is on the metrics list). `fail-fast: true` on a matrix cancels the remaining shards when one fails, which saves minutes but hides other failures; use it for the pull-request gate and consider turning it off on main when you want the complete picture.

### 4.6 Selective execution in a monorepo

A change to `web/` should not run the .NET tests. Two techniques:

- **Path filters** on the trigger (`on: pull_request: paths: ['web/**']`) work for a workflow per component. The catch: a required status check from a workflow that did not run stays "pending", blocking the merge, so teams either run a small always-on "gate" job or use a change-detection job.
- **Change detection**: a first job computes which components changed (with `git diff --name-only <base> <head>` or a path-filter action) and exposes the result as outputs; later jobs use `if: needs.changes.outputs.web == 'true'`. Skipped jobs count as success for dependants as long as they are skipped, not failed. GitLab expresses the same with `rules: changes:`, Jenkins with `when { changeset "web/**" }`, and build tools such as Nx, Turborepo and Bazel compute affected projects from the dependency graph itself.

Selective execution is the most powerful optimisation (it removes work entirely) and the most dangerous: if component A depends on a shared library and your filter only watches A's folder, you will skip tests that should have run. Include shared paths in the filter, run the full pipeline on main and nightly, and always compute the base commit correctly (the merge base, not the previous commit, for pull requests).

### 4.7 Concurrency, cancellation and failing fast

When a developer pushes twice in a minute, the first run is obsolete. A **concurrency group** gives runs on the same branch one slot and cancels the older one:

```yaml
concurrency:
  group: monorepo-${{ github.ref }}
  cancel-in-progress: ${{ github.ref != 'refs/heads/main' }}
```

Never cancel a run that deploys (a half-finished deployment is worse than a finished one) or one on `main` that produces release artifacts; give deployment jobs their own group with `cancel-in-progress: false`. In Jenkins, `disableConcurrentBuilds` and the `milestone` step play the same role; GitLab has "auto-cancel redundant pipelines" and `interruptible: true` on jobs. Also **fail fast**: put the cheapest checks (lint, type check, unit tests) before the expensive ones (image builds, integration tests), so a typo fails in 40 seconds instead of 12 minutes. Set `timeout-minutes` on every job so a hung job cannot consume a runner for the platform's default of hours.

### 4.8 Runner size and autoscaling

A bigger runner shortens CPU-bound steps (compilation, test suites) but not network-bound ones (downloads) and costs more per minute, so measure before upgrading. For self-hosted runners the lever is **autoscaling**: start runners when jobs queue and remove them when idle, which keeps queue time low without paying for idle machines. Actions Runner Controller on Kubernetes does this for GitHub (C15 and C23); on VMs, ephemeral runners created by a small controller do it. Autoscaling must keep the security rules of C11-L25: ephemeral, private, no untrusted code.

## 5. Architecture and working principles

### 5.1 From one long job to a graph

```text
BASELINE (one job, 25 min)
 setup > orders: install, lint, test, image > inventory: restore, build, test, image > web > worker > smoke

OPTIMISED (a graph)
 changes ----+--> orders-lint ----------------+
             |--> orders-test x3 (shards) ----+--> orders-image --+
             |--> inventory (restore, build, test, image) --------+--> smoke
             |--> web (install, test, build) ---------------------+
             '--> worker (install, test) -----------------------'
```

The optimised workflow changes five things at once, which is fine for a teaching lab and wrong for real work: change one thing at a time so you can attribute each saving. In order of typical payoff:

1. **Selective execution** removes whole jobs (a web-only change runs web and the smoke job only).
2. **Parallelism** (a DAG) turns the sum of components into the longest component.
3. **Caches** shorten the install and image steps.
4. **Sharding** divides the slowest test job.
5. **Concurrency** removes obsolete runs entirely.

### 5.2 Modelling before changing

The lab's `critical_path.py` reads a job graph and prints the wall-clock time, the total work and the critical path. Its two shipped models are assumptions (teaching numbers, not measurements of real runs):

```bash
python3 critical_path.py model/baseline.json model/optimised.json --compare
python3 critical_path.py model/baseline.json model/optimised.json --compare --changed web
```

```text
model/baseline.json: wall-clock 25.0 min, total work 25.0 job-minutes, 15 jobs
model/optimised.json: wall-clock 7.0 min, total work 17.0 job-minutes, 17 jobs
  critical path: setup -> inventory-restore -> inventory-build -> inventory-test -> inventory-image -> smoke
wall-clock saving: 72%   work saving: 32%
```

For a change to `web` only the optimised model gives 3.0 minutes (critical path `setup -> web-install -> web-build -> smoke`). Two things to notice. The critical path of the optimised pipeline is the .NET chain, so that is the next thing to attack. And the work saving (32 percent) is smaller than the wall-clock saving (72 percent): parallelism buys time, caching and selection buy money. A model like this is cheap to build from the run history and tells you where to look before you edit YAML.

### 5.3 What a cache hit actually saves

A cache saves the download and unpack time, not the install logic. Think of three runs: a **cold** run (empty cache) which costs a little more than no cache because it also uploads; a **warm** run (exact key hit) which skips most of the fetch; and a **partial** run (restored from a `restore-keys` fallback) which downloads only what changed. Measure all three, because the cold run is what a new branch or an evicted cache gets, and a pipeline that is fast only when warm will surprise you after every dependency update. Record the **cache hit rate** (the setup actions and `actions/cache` report a hit or miss in the log) as a metric of its own.

### 5.4 Correctness is a constraint, not a trade-off

Every optimisation is a way of not running something, and every one has a way to hide a failure: a cache key that does not include the tool version, a path filter that misses a shared folder, a cancelled run that was the last chance to catch a regression, a shard that silently runs no tests. Guard each one: run the full pipeline on `main` and on a schedule, fail a job whose test count is zero, include shared paths in filters, and compare results of the optimised and the baseline pipeline on the same commit before you retire the baseline.

## 6. Real-world engineering examples

These are illustrative scenarios.

**The cache that never hit.** A team added `cache: npm` and saw no speed-up. The lock file lived in a subfolder, so the default path (`package-lock.json` at the repository root) matched nothing and the action silently saved nothing. Setting `cache-dependency-path` fixed it. The lesson was to read the cache log lines (`Cache restored from key ...` versus `Cache not found`) after adding any cache.

**The filter that skipped the library.** A monorepo used path filters per service. A change to a shared validation library under `libs/` ran no service tests, and the break reached `main`. The fix was to add `libs/**` to every service's filter, and to run everything on `main` so that nothing stays unverified for long.

**Sharding that made things worse.** A team split a 2-minute test job into eight shards. Each shard spent 90 seconds on setup, so the run took longer (about 100 seconds per shard) and cost four times as many minutes. They reduced to two shards only after measuring setup and test time separately.

**The cancelled deployment.** A concurrency group with cancellation covered a workflow that also deployed. A second push cancelled a deployment halfway, leaving staging in an undefined state. The deploy job moved to its own group with `cancel-in-progress: false`.

## 7. Technical demonstration

The model commands in 5.2 were run in the authoring environment. The workflow snippets were not run (no GitHub access); treat them as templates and check the version of each action.

### 7.1 Measuring a real pipeline

With the GitHub CLI authenticated for your practice repository:

```bash
gh run list --workflow monorepo.yml --limit 20 --json databaseId,startedAt,updatedAt,conclusion,event \
  | python3 -c '
import json, sys, datetime as d
runs = json.load(sys.stdin)
for r in runs:
    a = d.datetime.fromisoformat(r["startedAt"].replace("Z", "+00:00"))
    b = d.datetime.fromisoformat(r["updatedAt"].replace("Z", "+00:00"))
    print(r["databaseId"], r["conclusion"], round((b - a).total_seconds() / 60, 1), "min", r["event"])'
```

This prints each run's approximate duration. (`updatedAt` minus `startedAt` is an approximation that includes re-run time; for job-level timings use `gh run view <id> --json jobs`.) Record at least five runs for each scenario before you change anything, and compute the median.

### 7.2 Reading a job's critical path from real data

`gh run view <id> --json jobs` lists each job with `startedAt` and `completedAt`. Put the durations and the `needs` relationships into the model JSON format and run `critical_path.py`: the output names the chain to attack first.

### 7.3 Change detection

```yaml
changes:
  runs-on: ubuntu-24.04
  outputs:
    web: ${{ steps.diff.outputs.web }}
  steps:
    - uses: actions/checkout@<full SHA>
      with: {fetch-depth: 0, persist-credentials: false}
    - id: diff
      env:
        BASE: ${{ github.event.pull_request.base.sha || github.event.before }}
      run: |
        if git diff --name-only "$BASE" "$GITHUB_SHA" | grep -q '^web/'; then echo "web=true" >> "$GITHUB_OUTPUT"; else echo "web=false" >> "$GITHUB_OUTPUT"; fi
web:
  needs: changes
  if: needs.changes.outputs.web == 'true'
```

(The base commit arrives through an environment variable, not directly in the script, per C11-L25.) On the first push of a new branch `github.event.before` is all zeros and the `git diff` fails, which the lab's full workflow handles by treating a failed diff as "everything changed".

### 7.4 Caches and what the log says

```text
Cache restored from key: node-cache-Linux-x64-npm-<hash>        (a hit: the install step is fast)
Cache not found for input keys: node-cache-Linux-x64-npm-<hash>  (a miss: this run pays, and saves at the end)
```

(Wording differs between action versions; look for restore, not found and saved.) Compare the duration of the install step in the three cases of section 5.3.

### 7.5 Sharding

```yaml
strategy:
  matrix:
    shard: [1, 2, 3]
steps:
  - run: npx jest --shard=${{ matrix.shard }}/3
```

Each of the three jobs runs one third of the test files. Check the summed test counts equal the unsharded run: sharding must not drop tests.

### 7.6 The before and after table

| Scenario | Before (min) | After (min) | Change | Runs (links) |
|---|---|---|---|---|
| Full run, cold cache | | | | |
| Full run, warm cache | | | | |
| Web-only change | | | | |
| Two pushes within a minute (cancelled run) | | | | |

Fill it from real runs. The lab's pass criteria are a web-only change under 5 minutes and a full run at least 40 percent faster than the baseline.

## 8. Hands-on lab

**C11-LAB27: Halve the Brewbase monorepo pipeline** ([lab folder](../labs/LAB27_Halve_The_Brewbase_Monorepo_Pipeline/README.md)). Automation: partial (the workflow structure checks and the critical-path model run locally; measuring real before and after durations needs workflow runs on GitHub and is manual). About 150 minutes.

You start from a provided monorepo workflow that builds and tests every component on every push in about 25 minutes. You measure it, then apply caching, path filters, a DAG and test sharding. Success: a change to `web` alone completes under 5 minutes, a full run is at least 40 percent faster than the baseline, and a before/after table with run links is committed.

Check your work with `bash check.sh` in the lab folder.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Cache never hits | Key never matches (lock file path, changing key) or path wrong | Read the cache log lines; set `cache-dependency-path`; include only stable inputs in the key |
| Cache makes runs slower | Huge cache, slow restore, constant churn | Cache only downloads; measure restore time; drop what does not pay |
| A required check stays pending | Path-filtered workflow did not run | Use change detection inside one workflow plus an always-run gate job |
| Tests skipped that should have run | Filter misses shared paths | Add shared directories; full run on main and nightly |
| Sharded run is not faster | Setup dominates; too few runners; uneven shards | Measure setup vs test time; fewer shards; balance by timing |
| Sharded tests lose coverage of some files | Count mismatch | Compare summed test counts with the unsharded run |
| A deployment was cancelled halfway | Cancellation covered a deploy job | Separate concurrency group, `cancel-in-progress: false` |
| New branch fails the change-detection step | No previous commit (`before` is zeros) | Treat a failed diff as "all changed" |
| Docker build ignores the cache | Different `scope`, cache not exported (`mode`), layer order wrong | Distinct scope per image; `mode=max` for multi-stage; copy manifests first |
| Fast on warm runs, slow on new branches | Cold-cache cost not measured | Measure cold, warm and partial; share caches via the default branch |

**Debugging approach:** timestamps. Read the step durations in the log, find the largest step on the critical path, ask why it is slow (download, compile, wait for a runner), and change only that.

## 10. Best practices

- Measure first: median and p95 duration, queue time, flaky rate, work and cost, for named scenarios.
- Find the critical path and work on it; recompute after each change.
- Change one thing at a time and keep before/after data with links.
- Key caches on everything that changes content (OS, tool version, lock file); read the hit and miss lines.
- Order Dockerfiles for caching; export the build cache with a scope per image.
- Parallelise with a DAG, then shard only where test time dominates setup and runners are available.
- Skip work with change detection, but include shared paths and run everything on main and on a schedule.
- Cancel superseded pull-request runs; never cancel deployments or release builds.
- Put cheap checks first; set a timeout on every job.
- Keep correctness checks: non-zero test counts, comparison with the baseline, security rules from C11-L25.

## 11. Knowledge check

1. **(Multiple choice)** What determines the wall-clock time of a pipeline whose jobs can run in parallel? (a) The sum of all job durations, (b) The longest job, (c) The critical path, (d) The number of runners.
2. **(Multiple choice)** Which cache key is best for an npm cache? (a) `npm-cache`, (b) `npm-${{ github.sha }}`, (c) `npm-${{ runner.os }}-${{ hashFiles('**/package-lock.json') }}`, (d) `npm-${{ github.run_id }}`.
3. **(Conceptual)** Why can sharding a test job increase total cost although it reduces duration? Give the formula or an example.
4. **(Conceptual)** Explain why a path filter on a workflow can block merging, and give two ways to avoid it.
5. **(Conceptual)** Why must deployment jobs be excluded from `cancel-in-progress`?
6. **(Scenario)** A pipeline has jobs A (5 min), B (3 min, needs A), C (6 min, needs A), D (2 min, needs B and C). What are the wall-clock time, the critical path and the total work? Which job should you speed up first?
7. **(Scenario)** After adding `cache: npm` nothing got faster. List three things you check and in what order.
8. **(Scenario)** A change to a shared library was merged without running the service tests. What went wrong with the optimisation, and what two safeguards would catch it?
9. **(Practical)** Write the `concurrency` block that cancels superseded runs on pull-request branches but not on `main`.
10. **(Conceptual)** Why does a Docker layer cache need to be exported explicitly in CI, and what are two ways to store it?

Answers are in `exercises/L27_answers.md`.

## 12. Practical assignment

**A measured optimisation report.** Using the lab's baseline workflow (or your own monorepo workflow):

1. Measure the baseline: at least five runs each for a full run and a web-only change; record median and p95, and the work (job-minutes).
2. Build a job-graph model JSON of the baseline from real step timings and find its critical path with `critical_path.py`.
3. Apply the optimisations **one at a time** in separate commits (dependency cache, Docker cache, change detection, DAG, sharding, concurrency), measuring after each.
4. Write a report with a before/after table, the critical path before and after, the cache hit rate, the cost in job-minutes, and one optimisation you tried and **rejected** with the data that justified rejecting it.
5. Add two correctness guards (for example, a check that the sharded test counts sum to the unsharded count, and a full-run schedule).

Acceptance criteria: (1) web-only change under 5 minutes (or a stated, justified target for your repository); (2) full run at least 40 percent faster than baseline; (3) every optimisation has its own measurement with run links; (4) the report includes a rejected optimisation; (5) both guards exist; (6) `bash check.sh` passes. Hints in `exercises/L27_hints.md`; reference solution in `exercises/L27_solution.md`.

## 13. Lesson summary

- Measure first: duration (median and p95), queue time, flaky rate, work and cost, for named scenarios.
- Only the critical path determines wall-clock time; parallelism buys time, caching and selection buy money.
- Caches need correct keys and must be checked for hits; Docker layer caches must be exported (`gha` or `registry`) and the Dockerfile ordered for them.
- Matrices, DAGs and sharding cut duration but add setup cost; sharding pays only when test time dominates.
- Change detection removes work but must include shared paths and be backed by full runs on main.
- Concurrency groups cancel obsolete runs, but never deployments. Keep correctness guards.
- Next, C11-L28 assembles everything into a production-style pipeline with automated rollback.

## 14. Further learning

Optional:

- **GitHub Actions documentation**, GitHub: caching, concurrency, matrices and `needs`.
- **Continuous Integration (Martin Fowler)**, martinfowler.com: why a fast build matters, including the ten-minute guideline.
- **Grafana k6 documentation**, Grafana Labs: only if you extend the lab to measure deployed performance.
- **Jenkins User Documentation**, Jenkins project: parallel stages and build options for the Jenkins equivalents.
