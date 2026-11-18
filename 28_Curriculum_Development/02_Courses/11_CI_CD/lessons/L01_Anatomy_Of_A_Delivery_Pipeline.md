---
id: C11-L01
course: C11
module: C11-M1
title: Anatomy of a delivery pipeline
level: beginner
type: mixed
estimated_minutes: 90
prerequisites: [C10-L06]
environment: local
cost: "Free. Everything runs on your own machine; no accounts are needed."
tools: ["Ubuntu 24.04 (VM, WSL2 or native) or Git Bash with GNU make", "Node.js 22 or newer (current LTS recommended)", "GNU make", "Git", "Python 3"]
diagrams: [C11-D01]
labs: [C11-LAB01]
deprecations: [DEP-60, DEP-75, DEP-53, DEP-15]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Anatomy of a delivery pipeline

## 1. Lesson introduction

It is Friday, 16:40. Ravi finishes a fix to the Brewbase `orders-api`. His release routine lives in his head and in a text file: pull `main`, run `npm install`, run the tests "if there is time", build, copy the folder to a server, restart the service. This week he forgot the build step on one of the two servers, and for two hours half of the customers' orders were validated by the old code. Nobody could say which commit was running where, and Ravi could not reproduce the previous version because the old folder had been overwritten.

Nothing about this story needs a clever tool. It needs the routine to be **written down, run by a machine, run the same way every time, and to leave evidence**. That written-down, machine-run routine is a **delivery pipeline**. Every CI/CD product (GitHub Actions, GitLab CI/CD, Jenkins, Azure Pipelines, Bitbucket Pipelines and the rest) is a different machine for running the same few building blocks: a trigger, stages made of jobs made of steps, runners, a workspace, artifacts, caches and environments.

This lesson names those blocks, shows how they fit together in one diagram, and then makes you *be* the pipeline: you run the stages for the Node.js `orders-api` by hand with a Makefile, time each one, and decide which failure you would want to see first. Once you can do that, learning the syntax of any CI system is translation, not discovery.

**The problem this lesson solves:** replacing an undocumented manual release routine with a designed pipeline: knowing what the parts are, in what order they should run, and what must be built only once.

## 2. Prerequisites

- [C10-L06 Continuous integration, delivery and deployment](../../10_DevOps_Fundamentals/lessons/L06_Continuous_Integration_Delivery_And_Deployment.md): the definitions of continuous integration, continuous delivery and continuous deployment. This lesson recaps them in four sentences and then builds on them.
- Basic Git (commit, branch, tag) and a terminal. You do not need to know any CI product yet.

**Self-check:**

1. What is the difference between continuous delivery and continuous deployment? (In delivery every change is *releasable* and a person decides when to release; in deployment every change that passes is released automatically.)
2. Why do teams run tests on every pull request rather than once a week? (Small changes, fast feedback, the cause of a failure is easy to find.)
3. What is a build artifact? (The packaged output of a build, such as a tarball or a container image, that can be deployed.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Describe the building blocks shared by all CI/CD systems (triggers, stages, jobs, steps, runners, workspaces, artifacts, caches, environments).
2. Design a pipeline for one service that fails fast, builds once and promotes the same artifact.
3. Run the build, test and package stages by hand with a Makefile and measure each stage's duration.
4. Compare the main CI/CD tools and hosting models and select one for a given organisation.

## 4. Conceptual explanation

### 4.1 Four sentences of refresher

**Continuous integration (CI)** means every change is merged into the shared branch often and verified automatically (build plus tests) so that integration problems appear within minutes. **Continuous delivery** extends the automation so that every change that passes is *ready to release* at any time, usually with a person pressing the button. **Continuous deployment** removes the button: a change that passes every automated gate goes to production by itself. C10-L06 explains the differences and the reasoning; here we only need the shared idea that a **pipeline** is the automated path a change takes from a commit to an environment.

### 4.2 Pipeline as code

A pipeline can be defined in two ways.

- **Click-configured jobs:** you fill in forms in a web interface (older Jenkins "freestyle" jobs are the classic case). The definition lives inside the CI server. It cannot be reviewed in a pull request, cannot be restored from Git, and drifts between environments.
- **Pipeline as code:** a text file in the repository describes the pipeline: `.github/workflows/*.yml`, `.gitlab-ci.yml`, a `Jenkinsfile`, `azure-pipelines.yml`, `bitbucket-pipelines.yml`. The file is versioned with the code it builds, changes go through review, an old commit can be rebuilt with the pipeline it had then, and a branch can change its own pipeline safely.

Treat pipeline as code as the default. If you inherit click-configured jobs, the first improvement is usually to move them into a file.

### 4.3 Triggers: what starts a pipeline

A **trigger** (called an *event* in GitHub Actions, a *source* or *rule* in GitLab) is the reason a run exists. The common ones:

| Trigger | Typical use |
|---|---|
| Push to a branch | Verify every commit; on `main`, build the release candidate |
| Pull or merge request | Verify the proposed merge result before it is merged (the check a reviewer sees) |
| Tag push (for example `v1.4.0`) | Cut a release: build, publish, create release notes |
| Schedule (cron) | Nightly full test suites, dependency audits, rebuilds against fresh base images |
| Manual (a button or API call with inputs) | Deploy a chosen version, re-run a task, run an operational job |
| Upstream pipeline or webhook | A library build finishes and starts the pipelines of the services that use it |

The design question is always "which trigger gives the fastest useful answer for this audience?". A pull request needs quick, narrow feedback; a nightly schedule can afford a one-hour suite.

### 4.4 Stages, jobs and steps

The structure of a pipeline has three levels. The words differ between products but the shape does not.

- A **step** is one command or one reusable action: `npm ci`, `docker build`, "check out the repository".
- A **job** is an ordered list of steps that run together on **one runner**, in one workspace, sharing files and environment variables between steps. A job succeeds only if every step succeeds. Jobs are the unit of scheduling: each job starts on a runner of its own and does *not* see files from other jobs unless you pass them explicitly.
- A **stage** is a group of jobs that belongs together (build, test, deploy). Some systems have stages as a first-class concept (GitLab, Jenkins, Azure Pipelines). GitHub Actions has no stage keyword and expresses the same ordering with job dependencies (`needs`).

Two ways to order work:

- **Sequential:** B starts only after A passes. Required when B uses A's output (tests of a package need the package) or when A is a cheap gate that protects an expensive B.
- **Parallel:** jobs with no dependency start at the same time on separate runners. Lint, unit tests and a type check have no reason to wait for each other.

A pipeline is therefore a **directed acyclic graph (DAG)** of jobs: nodes are jobs, edges say "needs". Even tools that show stages as columns are drawing a simplified DAG.

### 4.5 Fail fast and feedback time

**Fail fast** means ordering the work so that a broken change is rejected by the cheapest possible check. If lint finds a typo in 20 seconds, nobody should wait 7 minutes for integration tests first.

Developers keep their attention on a change for only a few minutes. A long-standing guideline from the continuous-integration literature is that the main build should take about ten minutes or less. Treat it as a target to measure against, not a law: the point is that **feedback time** (commit to red or green) decides whether people run the pipeline or avoid it. Section 5 gives you a small model for reasoning about it with numbers.

Two rules follow: put checks in order of *cost* (cheap first) and *likelihood of failing* (likely first), and run independent checks in parallel.

### 4.6 Runners, agents and workspaces

Something has to execute the steps. It is called a **runner** (GitHub Actions, GitLab), an **agent** (Jenkins, Azure Pipelines) or a **build host** in generic terms.

- **Hosted** runners are machines the CI provider operates. You pay in minutes or get a free allowance. They start clean for every job, which makes results reproducible and removes cleanup work, but you cannot reach your private network from them without extra setup.
- **Self-hosted** runners are machines you operate. You control hardware, installed tools and network access (for example, a deploy job that must reach an internal server), but you are responsible for patching, capacity and, above all, security: a runner executes whatever code the pipeline contains.
- **Ephemeral** runners are created for one job and destroyed afterwards (a fresh container or VM each time). **Persistent** runners stay alive between jobs, so a job can see the leftovers of the previous one: build outputs, caches and sometimes secrets. Persistent runners are faster to start and easier to get wrong.

The **workspace** is the directory on the runner where the job works, usually the checked-out repository. It exists only for the duration of the job on an ephemeral runner. This is why files do not magically move between jobs.

### 4.7 Artifacts versus caches

These two are confused constantly, and mixing them up is the source of many mysterious failures.

| | Artifact | Cache |
|---|---|---|
| Purpose | The *output* you intend to keep, test or deploy | A *speed-up*: reuse of downloads or intermediate work |
| Examples | `orders-api-1.4.0.tgz`, a container image, a test report | `~/.npm`, `node_modules` keyed by the lock file |
| If it is missing | The pipeline is wrong; fail | The pipeline is slower but still correct |
| Lifetime | Retained deliberately (days to years) | Evicted freely |
| Identity | Versioned and, ideally, immutable | Keyed by a hash of the inputs |

A pipeline must be **correct without its cache**. If deleting the cache changes the result of a build (not just its duration), the build is not reproducible and the cache has hidden a defect.

### 4.8 Build once, deploy many

The most important design rule in delivery pipelines: **build the artifact one time, then promote that same artifact through every environment.** Do not rebuild for staging and again for production.

Why: a second build is a different build. It may download newer dependencies, run on a different base image or compile on a different day. If production runs an artifact that was *never* the one you tested, then your tests proved nothing about production. Instead:

1. Build once, with a version that identifies the commit (for example `1.4.0+3f9c2ab`).
2. Store the artifact immutably, and identify it by something that cannot change (a content digest).
3. Deploy that identical artifact to dev, then staging, then production. What differs per environment is **configuration** (hostnames, credentials, replica counts), supplied at deploy time and never baked into the artifact.

C11-L04 shows how to build and identify container images this way; C11-L18 builds the full promotion flow.

### 4.9 Environments and gates

An **environment** is a named place where the artifact runs: `dev`, `staging`, `production`. A **gate** is a condition for entering one: an automated check (tests, a security scan, a health probe) or a human approval. Gates trade speed for safety, so put expensive and human gates only where the risk justifies them, typically in front of production.

### 4.10 The tool landscape

The five products this course teaches in depth, plus the neighbours you will meet:

| Tool | Where it runs | Pipeline file | Typical home |
|---|---|---|---|
| GitHub Actions | GitHub-hosted or self-hosted runners | `.github/workflows/*.yml` | Code already on GitHub; open source; strong marketplace of reusable actions |
| GitLab CI/CD | GitLab.com or self-managed GitLab; GitLab Runner | `.gitlab-ci.yml` | One platform for code, CI, registry and security; popular for self-managed installs |
| Jenkins | You operate the controller and agents | `Jenkinsfile` (declarative or scripted Groovy) | Large, long-lived estates, custom needs, no vendor lock-in; very common in enterprise IT |
| Azure Pipelines | Microsoft-hosted or self-hosted agents, part of Azure DevOps | `azure-pipelines.yml` | Microsoft-centred organisations; strong with .NET and Azure |
| Bitbucket Pipelines | Atlassian-hosted or self-hosted runners | `bitbucket-pipelines.yml` | Teams on Bitbucket Cloud and Jira |
| Cloud-native (AWS CodePipeline and CodeBuild, Google Cloud Build) | Inside one cloud | Console, YAML or CloudFormation/Terraform | Pipelines that mostly deploy to that cloud (C17, C19) |
| Tekton, Argo Workflows | Inside a Kubernetes cluster | Kubernetes custom resources | Platform teams building a shared CI platform on Kubernetes (C15, C23) |

**Hosting models** cut across the products: *SaaS* (the provider runs everything; you bring code), *self-managed* (you run the server and the runners), and *hybrid* (a SaaS control plane with your own runners, which is how this course keeps hosted minutes free).

How to choose for an organisation, in order of weight:

1. **Where the code and the people already are.** A team on GitHub gets the least friction from GitHub Actions; moving CI away from the repository host adds integration work (status checks, permissions, webhooks).
2. **Constraints:** an air-gapped network or a rule that source code may not leave the building points to self-managed GitLab or Jenkins; heavy .NET and Azure deployment points to Azure Pipelines.
3. **Skills and the existing estate:** a hundred Jenkins jobs and a team that knows Groovy is a real asset, not an embarrassment.
4. **Cost model:** minutes, concurrent jobs and runner hosting. Free allowances change; re-check them when you decide.

There is rarely a wrong *product*; there are frequently wrong *designs* inside any product. The rest of the course concentrates on the design.

### 4.11 What changed

You will meet older articles and screenshots, so know these updates (checked 2026-11-17; the course's deprecation register has the sources):

- **AWS CodeStar** stopped accepting new projects on 31 July 2024 (DEP-60); use CodePipeline, or run GitHub Actions and deploy to AWS from it. **AWS CodeCommit** was closed to new customers in mid-2024 and **reopened to new customers on 24 November 2025** (DEP-15), so a tutorial that says "CodeCommit is dead" is out of date.
- **Bitbucket Server** (Atlassian's self-managed product) reached end of support on 15 February 2024 (DEP-75). The self-managed option is Bitbucket Data Center; everything else is Bitbucket Cloud. C11-L09 covers Cloud.
- **Docker Hub Automated Builds** (building images inside the registry from a linked repository) is deprecated, with access until 1 April 2027 (DEP-53). Build images in your own pipeline and push the result; C11-L04 shows how.
- **Pipeline-as-code is the default.** Click-configured Jenkins freestyle jobs still exist, but new work should start from a `Jenkinsfile`.

## 5. Architecture and working principles

### 5.1 One picture of a pipeline

```mermaid
%% C11-D01 Anatomy of a delivery pipeline (trigger to environment)
%% Used in: C11-L01. Alt text: A flowchart from left to right. A trigger starts a pipeline on a runner. Cheap checks (lint and unit tests) run in parallel, then one build job creates a versioned artifact stored in an artifact repository. Slower integration tests use that artifact, and the same artifact is then deployed to dev, staging behind an approval gate, and production.
flowchart LR
    T["Trigger<br/>push, pull request,<br/>tag, schedule, manual"] --> P["Pipeline starts<br/>(definition read from the repository)"]
    P --> C["Checkout<br/>on a runner"]
    subgraph FAST["Fast feedback (fail fast)"]
        direction TB
        L["Lint and format"]
        U["Unit tests<br/>+ coverage gate"]
    end
    C --> L
    C --> U
    L --> B["Build once<br/>version = semver + SHA"]
    U --> B
    B --> A[("Artifact repository<br/>immutable, by digest")]
    A --> I["Integration tests<br/>against the same artifact"]
    I --> D1["Deploy: dev"]
    D1 --> D2{"Approval gate"}
    D2 --> S["Deploy: staging"]
    S --> D3{"Approval gate"}
    D3 --> PR["Deploy: production"]
```

*Figure C11-D01. Anatomy of a delivery pipeline, from trigger to environment.*

How to read it:

1. A **trigger** (a push, a pull request, a tag, a schedule or a click) creates a pipeline run. The pipeline definition is read from the repository at the triggering commit.
2. A **runner** checks out the code into a fresh workspace.
3. Cheap checks run **in parallel** (lint, unit tests with a coverage gate). If either fails, the pipeline stops here and the developer has an answer in about a minute.
4. When both pass, **one** job builds the artifact and gives it a version that names the commit. The artifact is stored in an **artifact repository**, where it is immutable and has a digest.
5. Slower tests (integration) run against that stored artifact, not against a fresh rebuild.
6. The same artifact is deployed to **dev**, then, after an approval gate, to **staging**, then, after another gate, to **production**. Only configuration changes between environments.

Alt text: a left-to-right flow from trigger through fast parallel checks, one build, an artifact repository and integration tests, then dev, gated staging and gated production, all using the same artifact.

### 5.2 A timing model: why order and parallelism matter

You can reason about feedback time with arithmetic before you write any YAML. The model below (`pipeline_model.py`, in the lab files) takes jobs with durations, dependencies and the chance that each is the job that catches a broken change, and computes two numbers: the **wall-clock time** when everything passes (the *critical path*: the longest chain of dependent jobs) and the **expected time to red** (how long a developer with a broken change waits, on average, for the failure to appear).

The durations are illustrative, in seconds: checkout 10, lint 20, unit tests 45, build 60, integration tests 120, package 30, end-to-end 150. The failure probabilities say: of broken changes, 30% are caught by lint, 35% by unit tests, 5% by the build, 20% by integration, 10% by end-to-end.

```bash
python3 pipeline_model.py
```

```text
Serial pipeline (each job needs the previous one)
  sum of all job durations   :  435 s
  wall clock, all green      :  435 s
  expected time to red       :  136.5 s
Parallel pipeline (cheap checks side by side)
  sum of all job durations   :  435 s
  wall clock, all green      :  250 s
  expected time to red       :   94.8 s
Best serial order of lint/unit/build for fastest red: lint -> unit -> build (50.0 s)
```

Check the serial number by hand: the finish times are checkout 10, lint 30, unit 75, build 135, integration 255, package 285, end-to-end 435. Weighted by the failure probabilities: 30×0.30 + 75×0.35 + 135×0.05 + 255×0.20 + 435×0.10 = 9 + 26.25 + 6.75 + 51 + 43.5 = 136.5 seconds.

What the numbers teach:

- **Parallelism shortens the all-green time** from the sum of the jobs (435 s) to the critical path (250 s) without changing a single test. It costs more runner capacity at the same moment, which is a real constraint on free plans.
- **Order shortens time to red.** In the serial design the developer with a lint error waits 30 s, but the one whose change breaks only the end-to-end suite waits 435 s. Putting cheap, likely-to-fail checks first makes the *average* wait smaller.
- **The expensive jobs dominate** both numbers. Later lessons attack them directly (caching, selective execution, splitting suites).

Real pipelines add queueing (a job waits for a free runner), start-up time and variance, so measure your own pipeline instead of trusting a model. The model's value is to show *where to look first*.

### 5.3 Where state lives

Because jobs start on separate runners, it helps to keep a map of what survives where:

| Thing | Between steps of one job | Between jobs of one run | Between runs |
|---|---|---|---|
| Files in the workspace | Yes | No (use artifacts) | No on ephemeral runners |
| Variables you `export` in a step | Depends on the tool (often no) | No | No |
| A cache | n/a | Yes, if restored | Yes, if the key matches |
| An artifact | n/a | Yes, if uploaded and downloaded | Yes, until retention expires |
| Secrets | Available to the steps you allow | Per job | Stored in the platform, not in the repository |

Remember this table when you wonder why a file "disappeared" between two jobs.

## 6. Real-world engineering examples

**Example 1: the rebuild that shipped a different dependency.** A team's pipeline builds a staging image on Tuesday and a production image on Thursday from the same commit. In between, a transitive dependency publishes a new patch version that changes a default. Staging tests passed; production behaves differently. The pipeline "built twice, deployed once each". Their fix is the principle of section 4.8: one build, a digest, promotion of that digest.

**Example 2: the twelve-minute pull request.** A pull-request pipeline runs everything in sequence: install, lint, tests, build, a 6-minute browser suite. Developers start opening pull requests late in the day and stop waiting for the result; reviewers approve before the check finishes. The team splits it: lint and unit tests (45 seconds) are required on every pull request, the browser suite runs on `main` and nightly. Feedback time drops, and the check people see is the check they trust.

**Example 3: the persistent runner that remembered.** A self-hosted runner reuses one workspace. A job writes a generated config file; a later job in an unrelated pipeline accidentally picks it up and deploys with the wrong endpoint. Moving to ephemeral runners (a fresh container per job) removes the entire class of problem at the cost of a slower start.

All three are illustrative scenarios built from common failure patterns, not reports about a specific organisation.

## 7. Technical demonstration

> Environment: Ubuntu 24.04 (or Git Bash with GNU make), Node.js 22 or newer, a repository folder `brewbase/` containing the `orders-api/` stand-in service that `setup.sh` of the lab creates. The stand-in is a small Node.js HTTP service with lint, unit tests, a build step and an npm package; it plays the role of the real Brewbase `orders-api`.

### 7.1 The pipeline as five commands

A person doing what the pipeline will later do runs these from `brewbase/orders-api/`:

```bash
npm ci --no-audit --no-fund      # install exactly what package-lock.json says
npm run lint                     # ESLint: static analysis
npm run format:check             # Prettier: formatting
npm run test:coverage            # unit tests, fail below 80% line coverage
npm run build                    # copy src/ to dist/ and write build-info.json
npm run package                  # npm pack: create the versioned tarball in dist/
```

`npm ci` (not `npm install`) deletes `node_modules` and installs exactly the versions in `package-lock.json`, and fails if the lock file and `package.json` disagree. That is the behaviour a pipeline wants: the same inputs give the same tree. C11-L03 returns to it.

### 7.2 Write it down once: a Makefile

A **Makefile** is a plain way to give each stage a name and encode the order. It is not a CI system, but it is the same idea in miniature and a good bridge: the pipeline file can call `make ci`, and a developer can run the very same thing locally.

```make
SHELL := /bin/bash
.SHELLFLAGS := -euo pipefail -c
API := orders-api

.PHONY: ci deps lint test build package

ci: deps lint test build package

deps: $(API)/node_modules/.package-lock.json
$(API)/node_modules/.package-lock.json: $(API)/package-lock.json
	@cd $(API) && npm ci --no-audit --no-fund

lint: deps
	@cd $(API) && npm run --silent lint && npm run --silent format:check

test: deps
	@cd $(API) && npm run --silent test:coverage

build: deps
	@cd $(API) && npm run --silent build

package: build
	@cd $(API) && npm run --silent package
```

Points worth understanding:

- Recipe lines start with a **tab**, not spaces. A space-indented recipe gives `*** missing separator. Stop.`
- `.SHELLFLAGS := -euo pipefail -c` makes every recipe fail on the first failing command, the same strict-mode habit as C06-L07.
- `ci: deps lint test build package` lists the stages in the order they should run; make stops at the first failing prerequisite and exits non-zero. That exit code is exactly what a CI system looks at.
- `deps` is a **stamp file**: `npm ci` re-runs only when `package-lock.json` is newer than the stamp. It is a tiny, local version of a cache keyed by the lock file.
- `package: build` says packaging needs a successful build.

Run it:

```bash
make ci
```

```text
added 102 packages in 14s
Checking formatting...
All matched files use Prettier code style!
✔ accepts a valid order (2.3ms)
... (nine tests in total)
ℹ all files    |  96.99 |    89.86 |   93.33 |
built orders-api 0.1.0 (3f9c2ab) into dist/
orders-api-0.1.0.tgz
-rw-r--r-- 1 ravi ravi 3156 Nov 17 16:41 orders-api/dist/orders-api-0.1.0.tgz
```

(The package count and coverage figures were taken from a real run of the stand-in on Windows with Node.js 26; the timings, the commit SHA and the file size in your output will differ. The `make` recipes themselves are verified in the lab's check script, not in this text.)

### 7.3 See the failure signal

A pipeline is only useful if it can say no. Plant a defect and look at the exit code:

```bash
printf '\nconst plantedUnused = 1;\n' >> orders-api/src/validate.js
make ci; echo "exit code: $?"
```

```text
/home/ravi/brewbase/orders-api/src/validate.js
  28:7  error  'plantedUnused' is assigned a value but never used  no-unused-vars

✖ 1 problem (1 error, 0 warnings)
make: *** [Makefile:17: lint] Error 1
exit code: 2
```

make reports its own exit code 2 when a recipe fails (the line number in the message depends on your Makefile). A CI system reads any non-zero exit code as a failed step. Remove the planted line with `git checkout orders-api/src/validate.js`.

### 7.4 Measure each stage

Time each stage on its own with a small script (`scripts/timings.sh` in the lab) that calls `make <stage>` and records seconds into a Markdown table:

```text
| Stage | Seconds | Result |
|---|---|---|
| deps | 14 | pass |
| lint | 2 | pass |
| test | 3 | pass |
| build | 1 | pass |
| package | 1 | pass |
| total | 21 | |
```

The numbers above are an example of the *shape* of the result on a fast machine, not measured values. Yours go in `timings.md` and will become the baseline for C11-LAB03 and later, when you compare the hosted pipeline with doing it by hand.

## 8. Hands-on lab

**C11-LAB01: Be the pipeline, build orders-api by hand.** Tier `local`, free. About 60 minutes.

1. Run `bash setup.sh` (it creates `~/c11-lab01/brewbase` with the `orders-api` stand-in in a Git repository and copies `pipeline_model.py` next to it).
2. Write `Makefile` with targets `deps`, `lint`, `test`, `build`, `package` and `ci` as in section 7.2. Run `make ci` until it is green.
3. Plant a lint error and run `make ci`; plant a failing test and run it again; restore both with `git checkout`. Both runs must exit non-zero.
4. Write `scripts/timings.sh` (or adapt the one in the lab files) to produce `timings.md` with a row per stage.
5. Write `FAILURE_ORDER.md`: which failures you would want to see first and why, referring to your timings.
6. Run `bash check.sh`. Full instructions, expected output and troubleshooting are in the lab folder (`labs/LAB01_Be_The_Pipeline_Build_Orders_Api_By_Hand/README.md`).

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `Makefile:7: *** missing separator. Stop.` | Recipe lines indented with spaces | Use a real tab character at the start of every recipe line |
| `make: *** No rule to make target 'ci'` | `make` was run in the wrong directory, or the file is named `makefile.txt` | `cd` to the repository root; the file must be named `Makefile` |
| `npm ci` fails with "package.json and package-lock.json are not in sync" | Someone edited `package.json` without updating the lock file | Run `npm install` once on a developer machine and commit the new lock file |
| `npm run lint` passes locally but fails in the pipeline | Different tool versions or an untracked local file | Pin versions in the lock file; build from a clean checkout |
| Tests fail only when run all together | Tests share state (a global, a port) | Make tests independent; use port 0 for test servers |
| "It is a pipeline, so it must be correct" | Confusing automation with verification | A pipeline proves only what its checks check; list what yours does *not* cover |
| Every stage re-installs dependencies | No stamp or cache, so each job starts from nothing | Cache by lock-file hash (C11-L03) or share the workspace within one job |
| Release steps are done by hand "for now" | A manual step outside the pipeline | Move it into a pipeline job, even if it is triggered manually |

## 10. Best practices

- **Define the pipeline in the repository** and review changes to it like code.
- **Order by cost and likelihood:** cheap, frequent failures first; slow, rare ones later.
- **Run independent jobs in parallel**, and know how many runners you can really use at once.
- **Build once, promote the same artifact,** and identify it by a digest or an immutable version.
- **Keep the pipeline correct without the cache.** A cache may only make it faster.
- **Keep configuration out of the artifact** and inject it per environment at deploy time.
- **Make every script runnable locally** (a Makefile or a script the pipeline calls), so a failure can be reproduced without pushing commits.
- **Measure feedback time** and treat a slowing pipeline as a defect with an owner.
- **Prefer ephemeral runners** unless you can justify the persistence, and never run untrusted code on a persistent runner that holds secrets.

## 11. Knowledge check

Answers are in `exercises/L01_answers.md`.

1. **(Multiple choice)** A job in a pipeline run writes `report.html` into its workspace. A second job in the same run, on a different runner, tries to open that file. What happens?
   a) it finds the file, because the workspace is shared across a run  b) it does not find the file unless the first job uploaded it as an artifact and the second downloaded it  c) it finds the file only on self-hosted runners  d) it finds the file if both jobs have the same name

2. **(Multiple choice)** Which statement about caches is correct?
   a) A pipeline may rely on its cache for correctness  b) A cache is the same as an artifact  c) A pipeline must still give the right result when the cache is empty  d) A cache should never have a key

3. **(Conceptual)** In your own words, explain why "build once, deploy many" is safer than building separately for staging and production. Name two things that can differ between two builds of the same commit.

4. **(Scenario)** A pipeline runs: install (40 s), integration tests (4 min), lint (15 s), unit tests (30 s), build (50 s), in that order, one after the other. A typical broken change has a lint error. How long does the developer wait for the failure, and what is the smallest reordering that fixes most of the waiting? Which jobs could run in parallel?

5. **(Predict the output)** A model has jobs A (10 s, no needs), B (20 s, needs A), C (30 s, needs A), D (15 s, needs B and C). Unlimited runners, everything passes. What is the wall-clock time and which chain is the critical path? What is the sum of all durations?

6. **(Scenario)** The security team requires that source code never leaves the company network, and the company has 150 Jenkins jobs maintained by a team that knows Groovy. A manager proposes moving everything to a SaaS CI product "because it is modern". Give two arguments for keeping and improving Jenkins and one condition under which you would still migrate.

7. **(Practical)** Your Makefile prints `*** missing separator. Stop.` Identify the most likely cause and the one-line check that confirms it (hint: how can you see tabs in a file?).

8. **(Conceptual)** Explain the difference between an ephemeral and a persistent runner, and give one benefit and one risk of each.

9. **(Conceptual)** A colleague says "Docker Hub builds our images automatically, so we do not need CI for that." Give the status of that feature and one reason to build in your own pipeline even if it were available.

## 12. Practical assignment

**Scenario.** Brewbase's `orders-api` is released by hand. The team lead asks for a short design document and a working local pipeline before any CI product is chosen.

**Requirements.** Complete **C11-LAB01** and in addition produce `PIPELINE_DESIGN.md` in the repository with:

1. A diagram (Mermaid or ASCII) of your proposed pipeline for `orders-api`: trigger, jobs, which run in parallel, where the artifact is created and where it is stored, and which environments with which gates. Mark the job that fails fast.
2. A table of every job with its expected duration (from your `timings.md`, plus clearly labelled estimates for jobs you cannot yet run), what it blocks, and which trigger runs it (pull request, `main`, tag, nightly).
3. A *build once* statement: what is the artifact, how is it versioned, and what differs between environments.
4. A short recommendation of one CI product for a 12-person team on GitHub with no network restrictions, with two reasons and one risk.
5. One paragraph on what your pipeline does **not** verify.

Acceptance: `make ci` exits 0 on a clean checkout and non-zero on a planted lint error and on a planted failing test; `timings.md` has a row for each stage; `PIPELINE_DESIGN.md` contains the five parts above; `bash check.sh` prints PASS for every check. Hints: `exercises/L01_hints.md`. Reference solution: `exercises/L01_solution.md`.

## 13. Lesson summary

- A pipeline is the automated, repeatable path from commit to environment, defined as code in the repository.
- Its parts: triggers; stages made of jobs made of steps; runners (hosted or self-hosted, ephemeral or persistent) with a workspace; artifacts and caches; environments and gates.
- Jobs run on separate runners, so files move between them only as artifacts. A pipeline is a DAG of jobs.
- Fail fast: order by cost and likelihood of failure, parallelise independent work, and measure feedback time. A model with durations and failure probabilities shows where time goes.
- Artifacts are outputs you keep; caches are speed-ups and must never change the result.
- Build once, identify the artifact immutably, promote it unchanged; only configuration differs per environment.
- The five main tools differ in syntax and hosting but share these concepts. Choose by where the code lives, constraints, skills and cost.
- Updates: CodeStar stopped taking new projects in July 2024, CodeCommit reopened in November 2025, Bitbucket Server is retired, and Docker Hub Automated Builds ends in April 2027.

**Next:** C11-L02 turns these ideas into a real workflow on GitHub Actions.

## 14. Further learning

All optional.

- **Continuous Integration** (Martin Fowler): the classic description of the practice, including the build-time guideline. https://martinfowler.com/articles/continuousIntegration.html
- **Continuous Delivery** (Jez Humble): the site of the book that defined the deployment pipeline idea. https://continuousdelivery.com/
- **GitHub Actions documentation** (GitHub): the reference for the first tool we use in C11-L02. https://docs.github.com/en/actions
- **GitLab CI/CD documentation** (GitLab): the reference for the pipeline model GitLab uses, which we meet in C11-L08. https://docs.gitlab.com/ci/
