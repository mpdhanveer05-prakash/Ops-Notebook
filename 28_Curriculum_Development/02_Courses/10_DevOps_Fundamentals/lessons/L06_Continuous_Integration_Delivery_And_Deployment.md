---
id: C10-L06
course: C10
module: C10-M3
title: Continuous integration, delivery and deployment
level: beginner
type: mixed
estimated_minutes: 120
prerequisites: [C10-L05, C09-L04]
environment: saas-free
cost: "Free. The required part of the lab is local and needs no account. The optional GitHub part uses a public repository, where GitHub-hosted runner minutes are free; a private repository draws on the GitHub Free plan's monthly allowance."
tools: ["Git 2.28 or newer (recorded with 2.56.0)", "Python 3.8 or newer (recorded with CPython 3.13.17)", "Bash (Git Bash on Windows)", "Optional: a free GitHub account"]
diagrams: [C10-D06]
labs: [C10-LAB06]
deprecations: [DEP-38, DEP-51]
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Continuous integration, delivery and deployment

## 1. Lesson introduction

On Monday morning a Brewbase developer pulls the latest code from the main branch and the application does not start. Over the weekend two pull requests were merged, each reviewed and each showing a green check. Together they break the menu. By the time anyone notices, three more people have pulled the broken code, one has built a feature on top of it, and nobody is sure which of the two changes to undo. The team's next release is due Friday.

This is the situation that **continuous integration**, **continuous delivery** and **continuous deployment** exist to prevent or shorten. Three similar terms are in daily use, they are routinely mixed up, and the differences matter in meetings and interviews. They are also easy to fake: a team can own a pipeline tool and still integrate once a month, or call its release "continuous deployment" when a person clicks a button.

In this lesson you will learn what each practice means by what is automated and who decides to release, how a deployment pipeline moves one artifact through stages and gates, why the main branch must stay releasable, how feature flags separate deploying code from releasing a feature, and what to do the moment main goes red. This lesson teaches concepts and reasoning; building real pipelines is the job of C11. The lab gives you a main branch that is red and asks you to find out why and fix it.

**The problem this lesson solves:** integration problems found late are expensive and confusing. When changes are merged and verified in small, frequent steps by an automated process, a failure points at one small change and the fix is quick. When they are not, a failure points at a pile.

## 2. Prerequisites

- C10-L05: team structures. Pipelines are owned by the stream-aligned team and offered by the platform team; this lesson refers to that split.
- C09-L04: Git basics (branch, commit, merge) and the idea of a pull request. C09 owns branching strategies; this lesson explains only why they matter for integration.
- C01 level of software development: what a build and a test are.

**Self-check:**

1. What does a unit test do? (It runs a small piece of code with chosen inputs and checks the result against an expected value.)
2. What is a merge in Git? (Combining the changes of one branch into another.)
3. What is the difference between building software and running it? (Building turns source code into something runnable, the artifact; running executes that artifact somewhere.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Distinguish continuous integration, continuous delivery and continuous deployment by what is automated and who decides to release.
2. Explain the deployment pipeline idea, build once and deploy many, and why the main branch must stay releasable.
3. Distinguish deployment from release and explain how feature flags separate them.
4. Diagnose why a shared main branch is failing from pipeline logs and commit history, and restore it.

## 4. Conceptual explanation

### 4.1 Continuous integration

**Continuous integration (CI)** is a practice in which every member of a team merges their work into a shared mainline (often called *trunk* or *main*) frequently, and each merge is checked by an automated build and test run. The word "continuous" is relative: the aim is integration so frequent that each change is small. Martin Fowler's well-known description of the practice emphasises, among others, these points, which we state in our own words:

- **Everyone integrates to the mainline often**, at least daily, rather than keeping work on a long-lived branch.
- **The build is automated and self-testing.** One command builds the software and runs tests that fail loudly if something is wrong.
- **Fix broken builds immediately.** A red build is the team's top priority.
- **The build is fast** enough to give feedback within minutes, so that people run it before and after merging. A common rule of thumb from the CI literature is a build of about ten minutes; treat it as a goal, not a law.
- **Everyone can see the state of the build** and what was last changed.

The thing being integrated is code, and the thing that makes it *continuous integration* is not the server. A CI server (GitHub Actions, GitLab CI, Jenkins and others) is a tool that runs the build. If developers merge once a fortnight, the server is a fortnightly build tool. CI is a **behaviour**; the tool supports it.

Why does it help? Integration problems grow faster than the size of the change. Two changes that touch related code can conflict in meaning even if Git merges them without complaint (you will see this in the lab). The smaller each change, the fewer places it can conflict, and the easier it is to point at the cause when the build goes red.

### 4.2 Trunk-based development and long-lived branches

**Trunk-based development** is a branching approach in which developers work on very short-lived branches (hours to a day or two) or directly on the trunk, and the trunk is always kept in a releasable state. The opposite pattern is the **long-lived feature branch**: a branch that lives for weeks, diverges from main, and is merged in one large step. This is where "merge hell" comes from.

The research in *Accelerate* (Forsgren, Humble and Kim, 2018) and the DORA programme that followed measured trunk-based development through characteristics such as few active branches, short branch lifetimes and no code freezes, and found these associated with better software delivery performance. This is an association from survey research, not proof that a single branch rule causes better results, and it holds alongside other practices such as test automation and continuous delivery. What it supports is a sensible default: keep changes small and integrate them often. C09 teaches branching strategies in detail; the point here is that your branching approach decides whether CI is possible.

Short-lived branches with pull requests are compatible with CI as long as they really are short and as long as the checks run on them. A pull request that stays open for two weeks is a long-lived branch with a nicer interface.

### 4.3 Continuous delivery

**Continuous delivery (CD)** extends CI: every change that passes the automated checks is *potentially releasable*. The software is built, tested and prepared so that releasing it to production is a low-risk, routine act that a person can trigger at any time, "push-button". The practice was described in detail in the 2010 book *Continuous Delivery* by Jez Humble and David Farley.

The defining test is a question: **if the business asked for a release right now, could we do it safely within minutes or hours, without a special preparation phase?** If the honest answer is "we would need a week of testing and a release weekend", you are doing CI at best, not continuous delivery.

Notice that the release itself is still a decision. A person (or a business process) chooses *when* to put a particular version in front of customers. The automation guarantees the *ability* to release; the decision stays human.

### 4.4 Continuous deployment

**Continuous deployment** goes one step further: every change that passes all the automated checks is deployed to production **automatically**, with no manual approval. There is no release button; the pipeline is the release process.

This is a stronger commitment than continuous delivery. It needs excellent automated tests, fast and safe rollback or roll-forward, monitoring that notices a bad deployment quickly, and small changes. Many organisations deliberately choose continuous delivery and not continuous deployment, because of regulation, product constraints or risk appetite. Neither is "better" in all cases; continuous deployment is a design choice to be earned, not a badge.

### 4.5 The three side by side

| | Continuous integration | Continuous delivery | Continuous deployment |
|---|---|---|---|
| What is automated | Build and test on every merge to main | CI plus packaging, deployment to test environments and release preparation | All of the previous, plus the production deployment |
| Who decides to release | Not addressed | A person or business process, at any time | Nobody: every passing change is released |
| Outcome | Main is always integrated and tested | Main is always releasable | Main is always in production, within minutes of passing |
| Typical failure | Integrating monthly while owning a CI server | A "release week" before a release | Deploying untested changes automatically |

The most important distinction to remember is who decides. In continuous delivery, a human presses the button. In continuous deployment, the passing pipeline is the button.

*A common slip:* people say "CD" without saying which one. In conversation, ask. Both phrases abbreviate to CD, and they mean different things.

### 4.6 The deployment pipeline

A **deployment pipeline** is the automated path that takes a change from commit to production through stages that each give a verdict. Each stage is a **quality gate**: if it fails, the change goes no further and the team is told. A typical pipeline:

1. **Commit stage:** compile or package, run fast unit tests and static checks. Aim for minutes. If it fails, the commit is rejected.
2. **Artifact creation:** produce one versioned, immutable artifact (an archive, a container image, a package).
3. **Test environment stage:** deploy that artifact to a test or staging environment and run slower tests: integration tests, acceptance tests, smoke tests.
4. **Further stages as needed:** performance, security scans, manual exploratory testing.
5. **Release stage:** deploy the same artifact to production, either on a person's command (delivery) or automatically (deployment).
6. **Post-deployment verification:** check that the deployment is healthy (smoke tests, monitoring), with a way back if it is not.

Stages are ordered by **speed and by confidence**: the fastest and cheapest tests run first, so most mistakes are found in minutes, and the slow, expensive tests run only on changes that already passed the quick ones.

### 4.7 Build once, promote the same artifact

A critical rule: **build the artifact once, and deploy that same artifact to each environment.** Do not rebuild for staging and again for production. If each environment gets its own build, then what you tested in staging is not what you ship: a different dependency version, a different compiler flag or a changed timestamp could make production differ from the thing you verified.

The same rule leads to **configuration kept outside the artifact**. The artifact is identical everywhere; what differs between environments (database addresses, credentials, flags) is supplied when it runs. The twelve-factor method states the same idea: store configuration in the environment, not in the code (C10-L07 returns to this). In practice, you verify "same artifact" with a checksum or an image digest: the pipeline records the identifier of what it tested and refuses to deploy anything else.

### 4.8 Deployment versus release, and feature flags

These two words are often used as synonyms. They are different:

- **Deployment:** putting a version of the software into an environment, so that it runs there. A technical act.
- **Release:** making a feature available to users. A business act.

If you can deploy without releasing, you can deploy often and safely, and release when the business is ready. The tool for that is the **feature flag** (also called a feature toggle): a condition in the code that turns a feature on or off at runtime according to configuration, without a new deployment. Code for the oat latte can be merged to main and deployed to production with the flag off; when the shops are ready, someone switches the flag on, and if something goes wrong, off again, in seconds.

Related practices:

- **Dark launch:** run the new code path in production for real traffic but without showing its result to users (for example, compute the new price in the background and compare it), to gather evidence before release.
- **Progressive rollout:** turn the flag on for a small share of users, watch the metrics, then widen.

Flags have costs. Each flag adds a code path that must be tested in both states; old flags that nobody removes become clutter and a source of bugs. Treat flags as short-lived by default: create, release, remove, with an owner and an expiry date. Long-lived operational flags (a kill switch for a dependency) are legitimate, but they should be few and documented.

### 4.9 The stop-the-line rule

In a factory using Lean ideas, any worker can stop the production line when they see a defect, because passing a defect downstream makes it more expensive. The CI equivalent is the **stop-the-line rule**: **when main is red, the next change to main is the fix (or a revert), and nothing else merges until it is green.**

The reasons are practical. While main is red, nobody can tell whether their own change is good, because the failure is mixed in with their result. Every extra merge on top of a red main makes the cause harder to find. And a red main that stays red teaches the team that red does not matter, which ends the practice.

The rule has a consequence for habits. Two responses are acceptable: **revert** the offending change (fast, restores a known state, and the change can return later) or a **forward fix** (quick when the cause is obvious and small). Which to choose depends on how clear the cause is and how long the fix takes; if in doubt, revert. What is not acceptable is leaving main red while a team debates whose fault it is.

## 5. Architecture and working principles

### 5.1 One pipeline, three practices

The diagram shows a single pipeline and where each practice ends.

```mermaid
%% C10-D06 CI vs continuous delivery vs continuous deployment
%% Used in: C10-L06. Alt text: One pipeline runs left to right: commit to trunk, build and unit tests, package the artifact once, deploy to staging with acceptance and smoke tests, then a release decision, then production. Continuous integration covers the first two stages, continuous delivery covers everything up to a releasable artifact with a manual release decision, and continuous deployment removes the manual decision so every passing change reaches production.
flowchart LR
    A["Commit to trunk<br/>(small, frequent)"] --> B["Build and fast tests<br/>(red build stops the line)"]
    B --> C["Package artifact once<br/>(versioned, immutable)"]
    C --> D["Deploy to staging<br/>acceptance and smoke tests"]
    D --> E{"Release decision"}
    E -->|"Continuous delivery:<br/>a person pushes the button"| F["Production"]
    E -->|"Continuous deployment:<br/>automatic when gates pass"| F
    F --> G["Monitor and learn"]
    G -.->|"feedback"| A
    classDef ci fill:#dbeafe,stroke:#1d4ed8,color:#111
    classDef cd fill:#dcfce7,stroke:#15803d,color:#111
    class A,B ci
    class C,D cd
```

*Figure C10-D06. CI, continuous delivery and continuous deployment on one pipeline. The two blue boxes are continuous integration; the green boxes are what continuous delivery adds; the release decision is where the two kinds of "CD" differ.*

How to read it:

1. A developer commits a small change to trunk (or merges a short-lived branch).
2. The commit stage builds and runs the fast tests. If they fail, the line stops: this is the CI feedback loop.
3. If they pass, the pipeline packages one artifact, versioned and immutable. This artifact is the only thing that will be deployed anywhere.
4. The artifact is deployed to staging and put through slower tests. If it passes, the change is **releasable**: this is where continuous delivery has done its job.
5. The release decision follows. In continuous delivery, a person chooses when to deploy to production. In continuous deployment, the passing pipeline deploys automatically.
6. Production is monitored. What is learned feeds the next change (the dotted line back to the start).

*Alt text: One pipeline runs left to right: commit to trunk, build and unit tests, package the artifact once, deploy to staging with acceptance and smoke tests, then a release decision, then production. Continuous integration covers the first two stages, continuous delivery covers everything up to a releasable artifact with a manual release decision, and continuous deployment removes the manual decision so every passing change reaches production.*

### 5.2 Why two green pull requests can make a red main

Pull request checks test the branch as it was, usually merged with the base as it was *when the check ran*. Suppose two pull requests are open at the same time:

- **PR 1** changes how prices are represented (dollars to whole cents).
- **PR 2** adds a new menu item written in the old representation.

Each is tested against the same main, and each passes. They touch different files and Git merges both without a conflict. But the *meaning* of a price changed in PR 1 and PR 2 relied on the old meaning. After both merge, main is broken, and no check ever tested the combination. This is a **semantic merge conflict**: no textual conflict, but a conflict of assumptions. It is the core of the lab.

There are three defences, and teams usually combine them:

| Defence | What it does | Cost |
|---|---|---|
| Require branches to be up to date before merging | A pull request must include the current main and be re-tested before it can merge | More re-runs; contributors must update branches |
| Merge queue | The platform tests each pull request on top of the changes queued before it, then merges in order | Needs platform support; adds latency |
| Small, frequent merges plus a fast pipeline | Fewer pull requests overlap, and the window of overlap is short | A cultural change, which needs the pipeline to be fast |

None of them removes the need for the stop-the-line rule, because some failures only appear after a merge (for example, a test that depends on the date, or an environment change).

### 5.3 What a quality gate must be to be useful

A gate earns its place if it is **fast enough to run on every change, reliable and informative**.

- **Reliable:** a test that fails randomly (a *flaky* test) trains people to rerun until green. A flaky gate is worse than no gate, because it teaches them to ignore red. Quarantine or fix flaky tests quickly.
- **Fast:** a pipeline that takes an hour will not be run before every merge, and so integration will drift back to being infrequent.
- **Informative:** a failure should name what failed and where. "Build failed" is not enough; the log should lead to a line.
- **Placed early:** run cheap checks (formatting, unit tests, static analysis) first and expensive checks later.

A familiar shape for the test mix is the **test pyramid**: many fast unit tests at the base, fewer integration tests in the middle, few slow end-to-end tests at the top. It is a heuristic, not a rule, but it explains why pipelines run unit tests first.

### 5.4 Pipelines as code

A modern pipeline is defined in a file kept in the repository, for example a YAML workflow. This matters for the same reasons as any "as code" practice: the pipeline is reviewed, versioned and reproducible, and a change to the pipeline travels with the change it supports. On GitHub the workflow files live in `.github/workflows/`. The names differ on other platforms, the idea does not. C11 teaches pipeline design in depth.

**What changed.** If you follow older tutorials you may meet instructions that no longer work, and some failures in a pipeline are not your code. GitHub Actions has retired or deprecated several things that copied workflows often contain (DEP-38, DEP-51):

- Actions run on a JavaScript runtime that GitHub updates over time; old major versions of an action (for example `actions/checkout@v3`) can stop working or warn. Use a current major version and check the action's release page. The current default runtime moved on from Node 20 in 2026.
- The `::set-output` workflow command is deprecated; write outputs by appending `name=value` to the file named in `$GITHUB_OUTPUT`.
- `actions/upload-artifact` and `download-artifact` v3 stopped working in early 2025 and `actions/cache` v1 and v2 were shut down; use v4 or newer.
- The `ubuntu-20.04` hosted runner image was retired in April 2025; use `ubuntu-24.04` or `ubuntu-latest`.

When a copied workflow fails immediately, read the first lines of the log for such messages before you suspect your code.

### 5.5 Reading a failing pipeline

Pipeline failures follow a simple procedure:

1. **Find the first failing step.** Later steps may fail only because of the first. Scroll to the first red mark.
2. **Read the error at the end of that step's log**, not only the last line: look for the traceback, the exit code and the name of the test.
3. **Find what changed.** Compare with the last green run: which commits are in between? Use the commit list and `git log`. A `git bisect` finds the first bad commit by testing the commits between a good and a bad one automatically.
4. **Reproduce locally** with the same command the pipeline runs. If you cannot reproduce, the difference is in the environment (versions, variables, files not committed).
5. **Decide: revert or forward fix**, apply it through the normal process, and confirm main is green.
6. **Close the gap**: add the test that would have caught it and, if the process allowed the problem, change the process (branch protection, merge queue).

## 6. Real-world engineering examples

These are illustrative scenarios, not accounts of any named company.

### 6.1 "CI" that was a fortnightly merge

A team had a CI server that ran tests on every push to any branch, and a dashboard that proudly showed green. But developers worked on feature branches for two to three weeks. Every second Thursday there was an "integration day" when branches were merged and a day was lost to fixing conflicts and broken tests. The pipeline was automated, but the integration was not continuous. The team moved to short-lived branches merged within a day, hid unfinished work behind flags, and the integration day disappeared from the calendar.

### 6.2 Continuous delivery, with a person on the button

A bank-like organisation could not deploy automatically to production because its regulations required a recorded approval from a named person. It still built a pipeline that produced a signed artifact, ran all tests, deployed to a pre-production environment, and prepared the release with documentation and evidence assembled automatically. The approval became a button that a duty manager pressed once they had read the report. The time from approval to production fell from days to minutes. This is continuous delivery, and it satisfied the constraint. It would not be continuous deployment, and it did not need to be.

### 6.3 The flag that was never removed

A team shipped a new checkout page behind a flag, released it gradually, and moved on. Two years later the flag was still in the code, and the old page was still maintained. A new developer "cleaned up" the code, removed what looked like dead branches, and accidentally broke the fallback path that support relied on for a payment provider incident. The lesson is the flag lifecycle: an owner, an expiry date, a ticket to remove the flag and the old path once the release is complete.

### 6.4 A red main that stayed red

On a busy team, main went red at 10:00 because of a test that depended on the current date. Nobody fixed it because "it is only that one test". By 15:00 two further changes had merged on top and another test was failing for a different reason. Nobody could say whether their own change had caused a failure. The next morning the team stopped all merges, reverted two changes, fixed the date test, and wrote the stop-the-line rule on the team's wall. The cost of an hour of red was a day of confusion.

## 7. Technical demonstration

Three small demonstrations show the ideas in running code. They use Bash and Python, and run in Linux, macOS, WSL2 or Git Bash on Windows.

### 7.1 The workflow file, line by line

This is the workflow of the lab's repository. It is what a CI platform reads from `.github/workflows/ci.yml`.

```yaml
name: ci

on:
  push:
    branches: [main]
  pull_request:
    branches: [main]

permissions:
  contents: read

jobs:
  test:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@v5
      - name: Run the unit tests
        run: python3 -m unittest discover -s tests -v
```

What each part does:

- `on:` says when the pipeline runs: on every push to `main`, and on every pull request that targets `main`. The push trigger is what turns a bad merge into a visible red run.
- `permissions: contents: read` gives the job the least access it needs (read the repository). Least privilege applies to pipelines too.
- `jobs.test` is one job (its name `test` is the name you select as a required check in branch protection). `runs-on: ubuntu-24.04` selects a current runner image (DEP-51).
- `actions/checkout@v5` downloads the repository into the runner. The major version must be a current one (DEP-38); check the action's releases before you rely on this number.
- The last step runs the tests; a non-zero exit code fails the step and the job, and the run is marked red.

(This file was not run on GitHub when the lesson was written; the same test command was run locally. See the lab status note.)

### 7.2 Build once, promote the same artifact

This toy pipeline builds an archive once and "deploys" it to two environments by copying it, then verifies that both copies are byte-identical to what was built.

```bash
mkdir -p ~/c10-l06-demo/src && cd ~/c10-l06-demo
echo 'print("Brewbase menu 1.4.0")' > src/app.py
cat > pipeline.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
VERSION="${1:-1.4.0}"
mkdir -p artifacts staging production

echo "== commit stage: build the artifact once =="
tar -czf "artifacts/menu-$VERSION.tar.gz" -C src .
SUM=$(sha256sum "artifacts/menu-$VERSION.tar.gz" | cut -d' ' -f1)
echo "built menu-$VERSION.tar.gz  sha256=${SUM:0:12}..."

for ENV in staging production; do
  echo "== deploy to $ENV: copy the SAME file, then verify its checksum =="
  cp "artifacts/menu-$VERSION.tar.gz" "$ENV/"
  GOT=$(sha256sum "$ENV/menu-$VERSION.tar.gz" | cut -d' ' -f1)
  if [ "$GOT" = "$SUM" ]; then echo "$ENV: checksum matches the tested artifact"; else echo "$ENV: MISMATCH"; exit 1; fi
done
EOF
bash pipeline.sh
```

```text
== commit stage: build the artifact once ==
built menu-1.4.0.tar.gz  sha256=e1a355256d74...
== deploy to staging: copy the SAME file, then verify its checksum ==
staging: checksum matches the tested artifact
== deploy to production: copy the SAME file, then verify its checksum ==
production: checksum matches the tested artifact
```

Your hash prefix will differ, because the archive stores file timestamps. That is itself a lesson: **rebuilding gives a different artifact**, which is exactly why you do not rebuild per environment. `set -euo pipefail` stops the script on the first error; `sha256sum` prints the checksum, and `cut` keeps the first field. On macOS use `shasum -a 256` instead of `sha256sum`.

### 7.3 A feature flag separates deployment from release

```bash
cat > flags.py <<'EOF'
import json

FLAGS = json.loads('{"oat_latte_menu": false, "new_checkout_page": false}')


def menu():
    items = ["espresso", "flat white", "cold brew"]
    if FLAGS["oat_latte_menu"]:
        items.append("oat latte")
    return items


print("deployed, flag off :", menu())
FLAGS["oat_latte_menu"] = True
print("released, flag on  :", menu())
EOF
python3 flags.py       # python on Windows Git Bash
```

```text
deployed, flag off : ['espresso', 'flat white', 'cold brew']
released, flag on  : ['espresso', 'flat white', 'cold brew', 'oat latte']
```

The code for the oat latte is in the running program in both lines; only the flag changed. In a real system the flags come from configuration or a flag service and can be changed without a deployment. Note what is tested: both states of the flag need a test, or the "off" path may rot.

## 8. Hands-on lab

**C10-LAB06: Main is red** (tier: saas-free; the required part is local and offline; about 90 minutes; broken start). Instructions: `labs/LAB06_Main_Is_Red/README.md`.

`setup.sh` builds a small Git repository for a Brewbase menu service. Two pull requests were merged; each was green on its own; main is red. You read the history and the failing test output, use `git bisect` to find the first bad commit (a merge: the combination is the problem), explain why each pull request's checks passed, fix it through a branch and a merge, add a regression test, and write the branch protection settings (required status check, up-to-date branches or a merge queue) that would have prevented it. `check.sh` fails after setup and passes after the reference `solution.sh`. The lab is **partial**: the local repository part is automated and was run; pushing to GitHub, watching Actions and setting real branch protection are an optional manual part that needs a free GitHub account and were not run.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Main is red and people keep merging | The stop-the-line rule is not agreed | Agree it as a team rule; revert or fix forward first; enforce with branch protection |
| Every pull request is green but main breaks | PRs were tested against an older main (semantic merge conflict) | Require up-to-date branches or a merge queue; keep PRs small and short-lived |
| "CI" runs but integration is fortnightly | The tool exists, the behaviour does not | Merge small changes to trunk at least daily; use flags for unfinished work |
| Production differs from what was tested | Rebuilt per environment, or configuration baked into the artifact | Build once, promote the same artifact; keep configuration outside it |
| Tests pass on a laptop, fail in the pipeline | Different versions, missing files, environment variables | Reproduce with the pipeline's own command; pin versions; commit what the build needs |
| Pipeline fails immediately on a copied workflow | Retired runner or old action major (DEP-38, DEP-51) | Use `ubuntu-24.04`, current action majors, `$GITHUB_OUTPUT` |
| People rerun until green | Flaky tests | Quarantine and fix flaky tests; track the rerun rate |
| Pipeline takes an hour | Slow tests first, no parallelism, no cache | Order by speed; split slow tests out of the commit stage; cache dependencies |
| "We do CD" but a person approves every release | Continuous delivery described as continuous deployment | Say which: delivery has a human decision, deployment does not |
| Old flags pile up | No owner or expiry | Create a removal ticket when the flag is created; delete the flag and the dead path after release |
| `git bisect` points to the wrong commit | Stale compiled files, or a test that is not deterministic | Clean build output between steps; make the test command deterministic |

## 10. Best practices

1. **Integrate small changes to trunk at least daily.** Use short-lived branches and flags for unfinished work.
2. **Treat a red main as the team's top priority.** Revert or fix forward first; merge nothing else.
3. **Make the build self-testing, fast and reliable.** Fix flaky tests the day they appear.
4. **Order gates by speed.** Cheap checks first; slow checks only for changes that passed.
5. **Build once; deploy the same artifact everywhere.** Record its checksum or digest and keep configuration outside it.
6. **Protect main:** require a pull request, required status checks and up-to-date branches or a merge queue.
7. **Keep the main branch releasable.** If the answer to "could we release now?" is "no", find out why and fix that first.
8. **Separate deployment from release with flags**, and give every flag an owner and a removal date.
9. **State which "CD" you mean.** Continuous delivery has a human release decision; continuous deployment does not.
10. **Keep the pipeline as code, with least privilege and current versions** of runners and actions; review pipeline changes like any other change.

## 11. Knowledge check

Answers in `exercises/L06_answers.md`.

1. **(Multiple choice)** What is the key difference between continuous delivery and continuous deployment?
   a) Continuous deployment does not run tests
   b) In continuous delivery a person or process decides when to release; in continuous deployment every passing change is released automatically
   c) Continuous delivery is only for mobile apps
   d) Continuous deployment requires a CI server and continuous delivery does not

2. **(Conceptual)** A team has a CI server that runs tests on every push, but developers merge to main once every two weeks. Are they doing continuous integration? Explain with reference to what CI is.

3. **(Multiple choice)** A pipeline rebuilds the application separately for staging and production. What is the main risk?
   a) Builds are slower
   b) What was tested in staging is not byte-for-byte what is deployed to production
   c) It uses more disk space
   d) Production will not start

4. **(Conceptual)** Explain the difference between deployment and release, and how a feature flag lets a team deploy on Monday and release on Thursday. Give one cost of using flags.

5. **(Scenario)** Two pull requests were green. After both merged, main is red. Explain how that can happen and name two defences.

6. **(Scenario)** At 10:00 main goes red; by noon three more changes are merged on top. List what the team should have done at 10:05, and why leaving it red is costly.

7. **(Practical)** You see this workflow step failing immediately: `uses: actions/upload-artifact@v3` on `runs-on: ubuntu-20.04`. Name the two problems and the fix.

8. **(Conceptual)** Give two characteristics that a quality gate needs in order to be useful, and one example of a gate that makes things worse.

9. **(Practical)** Complete lab C10-LAB06 and state the first bad commit your bisect found, whether it was a merge commit, and why no single pull request was to blame.

## 12. Practical assignment

**Scenario.** Brewbase's menu service has a red main after the Friday merges. The team lead asks you to restore main, explain what happened in a way the team accepts as blameless, and stop it recurring.

Complete **C10-LAB06** (Part 1, local). In the repository, add a file `ANALYSIS.md` (committed on main) with:

1. The commit id (at least 7 characters) of the first bad commit that `git bisect run ./run_ci.sh` reported.
2. In three to six sentences, why each pull request was green on its own and why main was red after both merged (use the words "semantic" or "combination").
3. Whether you reverted or fixed forward, and why (use the word "revert" or "forward").
4. The two protection settings you put in `PROTECTION.md` and how each one would have stopped this.

**Acceptance criteria:**

1. `bash check.sh` passes: main is green, on main, clean working tree, a fix merged from a branch, a regression test for integer prices, the workflow still runs tests on pull requests and uses no retired items, `PROTECTION.md` names required status checks and up-to-date branches or a merge queue, and `ANALYSIS.md` cites the correct first-bad-commit id.
2. The analysis explains the failure without blaming either pull request or either author.
3. The regression test fails when a price is a float and passes when it is an int.
4. **Optional (manual):** the same repository on a public GitHub repository shows the red run on Actions and, after you add the ruleset, a pull request that fails its check cannot be merged.

Hints: `exercises/L06_hints.md`. Reference solution and marking notes: `exercises/L06_solution.md`.

## 13. Lesson summary

- **CI** is the practice of merging small changes to a shared mainline frequently, with an automated, fast, self-testing build, and fixing a red build first. It is a behaviour, not a server.
- **Continuous delivery** keeps main always releasable; a person or business process decides when to release. **Continuous deployment** releases every passing change automatically. Ask which "CD" is meant.
- A **deployment pipeline** takes a change through ordered quality gates; each gate gives a verdict, and fast gates run first.
- **Build once and promote the same artifact** to every environment; keep configuration outside it; verify with a checksum or digest.
- **Deployment is not release.** Feature flags separate them, at the cost of extra code paths that need removing and testing.
- **Two green pull requests can make a red main** (a semantic merge conflict). Defences: up-to-date branches, a merge queue, small and frequent merges.
- **Stop the line.** When main is red, the next change is the fix or a revert.
- Mind **what changed**: retired runner images and old action versions (DEP-38, DEP-51) break copied workflows.

**Next:** C10-L07 looks at infrastructure automation and everything as code: how the same discipline applies to servers and environments.

## 14. Further learning

All optional.

- **Continuous Integration** (Martin Fowler, Thoughtworks): the canonical description of the practice, updated in 2024. https://martinfowler.com/articles/continuousIntegration.html
- **Continuous Delivery** (Jez Humble): free summary of the principles and the deployment pipeline. https://continuousdelivery.com/
- **Trunk Based Development** (Paul Hammant and contributors): branching models that make CI possible. https://trunkbaseddevelopment.com/
- **DORA capabilities catalog** (DORA, Google Cloud): research-backed capabilities including continuous integration, continuous delivery and trunk-based development. https://dora.dev/capabilities/
