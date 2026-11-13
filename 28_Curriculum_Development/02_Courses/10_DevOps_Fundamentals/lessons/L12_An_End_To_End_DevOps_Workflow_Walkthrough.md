---
id: C10-L12
course: C10
module: C10-M5
title: An end-to-end DevOps workflow walkthrough
level: intermediate
type: hands-on
estimated_minutes: 180
prerequisites: [C10-L11]
environment: saas-free
cost: "Free on a public GitHub repository (Actions minutes and GitHub Pages are free for public repositories). No cloud account is used."
tools: ["Git 2.40 or newer", "Python 3.12 or newer (standard library only)", "A free GitHub account, a public repository, GitHub Actions and GitHub Pages (Part B of the lab)", "Bash (Linux, macOS, or Git Bash on Windows)"]
diagrams: [C10-D09]
labs: [C10-LAB12]
deprecations: [DEP-38, DEP-51]
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# An end-to-end DevOps workflow walkthrough

## 1. Lesson introduction

You have now read a great deal about DevOps: value streams, culture, flow, pipelines, metrics, anti-patterns. Each of those ideas is easier to talk about than to see. The danger is that you can recite "CI, CD, feedback loops, blameless review" and still not know what it feels like when a Brewbase change goes from an idea to a customer's phone, goes wrong, and comes back.

This lesson is the capstone of the course: you will follow **one small change**, adding an Oat Cortado to the Brewbase menu, through every step. You will create a backlog item with acceptance criteria, work on a branch, open a pull request, let automated checks run, merge, tag a release, watch a deployment and a smoke check, then ship a deliberately faulty change, detect it, **revert** it through the same pipeline, and write a short blameless note. At each step you will name the practice, the tool category and the evidence the step leaves behind. At the end you will calculate the lead time and the recovery time of *your own* change from that evidence, with the same definitions as C10-L09.

The point is not the tools. GitHub, GitHub Actions and GitHub Pages are chosen because they are free for public repositories and require no cloud account. The same workflow can be built with other Git hosts, other pipeline systems and other deployment targets, and the later courses do exactly that.

**The problem this lesson solves:** the practices of DevOps feel abstract until you operate them as one connected loop; running one change end to end, including a failure, shows how each practice produces the evidence the next one needs.

## 2. Prerequisites

- [C10-L11](L11_Anti_Patterns_And_How_Organisations_Improve.md): the anti-patterns that this workflow is designed to avoid (manual gates, big batches, no feedback).
- C09-L09 (pull requests, review and merge) and the C09 Git fundamentals: branches, commits, tags, `git revert`.
- C10-L06 (CI, continuous delivery, continuous deployment, deployment versus release) and C10-L09 (lead time and recovery time definitions).
- A free GitHub account for Part B of the lab. If you do not want one, Part A of the lab rehearses everything locally, offline.

**Self-check:**
1. What is the difference between deploying a change and releasing it?
2. What does `git revert` do, and how does it differ from `git reset`?
3. In the DORA definition, where does the lead-time clock start?

## 3. Learning objectives

After this lesson you will be able to:

1. **Trace** one change from backlog item to production, naming the practice, the tool category and the evidence produced at each step.
2. **Operate** a simple trunk-based workflow with pull requests, automated checks, a tagged release and a deployment.
3. **Recover** from a bad release by reverting through the same pipeline and record the recovery time.
4. **Calculate** the lead time and recovery time of your own change from the evidence the workflow produced.

## 4. Conceptual explanation

### 4.1 The whole loop on one page

Diagram C10-D09 shows the loop. Every box is a step, and every step produces something you can inspect afterwards.

```mermaid
%% C10-D09 One change end to end (backlog to production to learning)
%% Used in: C10-L12. Alt text: A change moves from backlog item to branch and pull request, through CI checks and review into main, to a tagged release, a deployment and a smoke check; a failed smoke check leads to a revert through the same pipeline and recovery, and a blameless note creates a follow-up backlog item, closing the loop.
flowchart LR
    B["Backlog item<br/>acceptance criteria"] --> BR["Branch and<br/>small commits"]
    BR --> PR["Pull request<br/>review + CI checks"]
    PR -->|"checks green,<br/>branch protection"| M["Merge to main"]
    M --> T["Release tag<br/>and artifact"]
    T --> D["Deploy to<br/>environment"]
    D --> S{"Smoke check<br/>and monitoring"}
    S -->|"healthy"| L["Learn: measure lead time,<br/>update backlog"]
    S -->|"signal: failing"| R["Revert commit<br/>through the same pipeline"]
    R --> T
    R --> N["Blameless note"]
    N --> F["Follow-up backlog item<br/>(for example: a missing test)"]
    L --> B
    F --> B
```

*Figure 1. One change end to end, from backlog to production to learning (C10-D09). The failure path (revert and note) uses the same pipeline as the success path and feeds the backlog.*

How to read it:

1. A **backlog item** states what customers need and how we will know it is done (acceptance criteria).
2. Work happens on a **branch** in **small commits**; the branch is short-lived.
3. A **pull request** asks for review and triggers **CI checks**; branch protection requires them to pass.
4. A green pull request is **merged to main**, the trunk that must always stay releasable.
5. A **release tag** names a specific commit, and the pipeline builds the **artifact** for it once.
6. The artifact is **deployed** to an environment.
7. A **smoke check** and monitoring answer "is it working for real?". If yes, the **learning** step records measurements and updates the backlog.
8. If not, a **revert** commit goes through the same tag, build, deploy path, restoring service, and a **blameless note** produces a **follow-up backlog item**, usually a missing test or check.

*Alt text: the success path loops back to the backlog through learning; the failure path loops back through the revert and the follow-up item.*

### 4.2 The steps, their practices and their evidence

Use this table as a checklist while you work and as the answer key to the assessment question "what evidence did this step produce?".

| # | Step | Practice | Tool category | Evidence it leaves behind |
|---|---|---|---|---|
| 1 | Backlog item | Describe customer need and acceptance criteria | Issue tracker | The issue: id, creation time, acceptance criteria |
| 2 | Branch and commits | Small batches, trunk-based development | Version control | Commits with authored times; branch name |
| 3 | Pull request and review | Peer review, shared ownership | Git host | PR with review comments, approvals, timestamps |
| 4 | CI checks | Continuous integration, shift left | CI service | Check runs with logs and status |
| 5 | Branch protection and merge | Keep main releasable | Git host settings | Merge commit; a record that checks were required |
| 6 | Release tag and build | Build once, immutable version | Version control and CI | Tag; build artifact with a version label |
| 7 | Deployment | Automated, repeatable release | CD / deployment service | Deployment record with time and environment |
| 8 | Smoke check and monitoring | Fast feedback from production | Test script and monitoring | Smoke result, alerts, dashboards |
| 9 | Incident and revert | Rollback by revert through the same pipeline | Version control and CD | Revert commit; new tag and deployment |
| 10 | Blameless note | Learning from failure | Document or wiki | A five-line note; no names blamed |
| 11 | Follow-up item | Close the loop | Issue tracker | A new backlog item (for example a test) |

### 4.3 Backlog item with acceptance criteria

A good backlog item is small and testable. Brewbase's item for this lesson:

```text
ISSUE-1: Add Oat Cortado to the menu
As a customer I can see an Oat Cortado on the menu with its price, so that I can order it.
Acceptance criteria:
  1. The item appears in the menu list as "Oat Cortado" with price 3.90.
  2. All existing items are unchanged.
  3. The unit tests and the smoke check pass.
```

The item's **creation time** is the start of the customer's wait, but not the start of the DORA lead-time clock. Both matter: the time from request to delivery (request lead time, from the issue) and the time from commit to production (change lead time, DORA). In this lab you will compute the second, and note the first.

Why acceptance criteria? They are the definition of "done" that the smoke check and the review can be matched against, and they make a faulty change definable as one that violates a criterion.

### 4.4 Branch, small commits, pull request and review

**Trunk-based development** means that developers integrate small changes into the main branch (the trunk) frequently, using short-lived branches or committing directly. It avoids the long-lived branches that produce painful merges and large, risky batches (C09 owns the branching strategies; C10-L06 covers why the trunk must stay releasable). The practice for this change: one branch, one or two small commits, one pull request, merged within hours.

A **pull request** (PR) is the proposal to merge a branch. It does three jobs: it triggers CI, it is the place for review, and it is the record: why a change was made, who agreed, what the checks said. A good PR is small (this one changes one file), links its issue ("Add Oat Cortado (ISSUE-1)") and has a description of how it was tested.

**Review** is a conversation, not a gate. The reviewer checks the acceptance criteria, reads the change, and asks "what could this break?". The more the pipeline checks automatically (tests, linting, build), the more the review can focus on design and risk.

### 4.5 CI checks and branch protection

**Continuous integration** (C10-L06) means every change is built and tested automatically when it is proposed. In the lab repository the workflow runs the unit tests (`python -m unittest discover -s tests`) and a build (`python build.py dist`) on every pull request and every push to `main`.

**Branch protection** is a Git host setting that turns the practices into rules: for `main`, require a pull request, require the named status check (`test-and-build`) to pass before merging, and optionally require an approval. This is what makes "main is always releasable" more than a hope: no one can merge a change whose checks failed.

A caution that connects to C10-L11: branch protection that requires three approvals from three different teams is CAB theatre by another name. Keep the rule simple: automated checks always, a peer review where a human adds information.

### 4.6 Release tag and artifact: build once, name it

A **release tag** is a permanent name for one commit, for example `v1.1.0`. The pipeline builds the **artifact** (here, the `dist/` folder of static files; later, a container image) for that tag once, and the thing that is deployed is exactly that artifact. This is the "build once, deploy many" idea from C10-L06: what you tested is what you ship. The tag also gives you something to talk about: "v1.2.0 broke the menu" is unambiguous in a way that "the Tuesday release" is not.

The version numbers here follow a simple convention (MAJOR.MINOR.PATCH): a new menu item is a minor change, a revert of a bad release is a patch, hence v1.1.0, v1.2.0 and then v1.2.1. You do not need a convention to learn the loop, but you do need *some* convention so that tags sort and mean something.

### 4.7 Deployment, smoke check and the first signal

**Deployment** puts the artifact into an environment. In this lab, pushing a tag starting with `v` makes the pipeline publish the built site to GitHub Pages. **Release** is the moment customers can use the change; here deployment and release coincide, but feature flags (C10-L06) are the way to separate them when they should not.

A **smoke check** is a small, fast test run against the *real, deployed* environment that answers "is it basically working?". Ours (`smoke.py`) loads the published page and the menu data and checks that every item is present and shows a valid price. It is deliberately not a full test suite: it exists to give a fast signal from the real environment, where things can differ from the build machine (configuration, caches, a missing file).

**Monitoring** is the continuous version of the smoke check: dashboards and alerts that tell you something is wrong in production even when nobody is deploying. For this lesson the smoke check is the monitoring signal; C25 teaches the real thing. Notice the order: the check runs *after* deployment, so for a short time customers could see a broken menu. That is a trade-off you should be able to discuss: a pre-deployment check is cheaper to recover from; a live check catches environment problems. Mature pipelines use both, plus progressive delivery (canary releases, C11) to limit who sees a bad release.

### 4.8 Incident, rollback by revert, and recovery

In the lab you ship a faulty change on purpose: a menu item with a misspelled price field (`prize` instead of `price`). The unit tests pass because they check ids and names, not prices. The build succeeds, because the build was written to tolerate a missing price and shows `$NaN`. The smoke check, run against the live site, fails. This is a realistic failure: not a crash, but a quiet corruption that tests did not cover.

**Recovery** options:

- **Roll back (revert):** make a new commit that undoes the faulty change (`git revert -m 1 <merge-commit>` for a merge commit), tag it, and let it go through the **same pipeline**. The history stays honest (the bad change and its reversal are both visible), and the path to production is the one you trust.
- **Roll forward:** fix the bug in a new change and release it. Faster only if the fix is obvious and small; otherwise riskier, because you are making a new untested change during an incident.
- **Switch off a feature flag:** the fastest recovery if the change was behind a flag, with no deployment at all.

Default to the option that restores service fastest and with least new risk; for a small, well-understood change, that is usually the revert. Avoid "git reset --hard and force-push" on a shared trunk: it rewrites history others have, and it destroys the evidence of what happened.

### 4.9 The blameless note and the follow-up item

A **blameless review** (C22 owns the practice) asks what in the system allowed this to happen and what will change, not who made the mistake. For this lesson a five-line note is enough:

1. What happened (the facts, with times).
2. Why it got through (which checks did not cover it).
3. How we found out.
4. How we recovered.
5. What we will change (one specific, owned action).

The last line becomes a **follow-up backlog item**: "add a unit test that every menu item has a numeric price". That closes the loop in the diagram: the failure improved the system for the next change. If a note ends with "be more careful", it is not blameless in effect; it blames individuals. If the action is a test, a check or a pipeline change, the system learned.

### 4.10 Computing lead time and recovery time from the evidence

The definitions are those of C10-L09, applied to one change:

- **Change lead time** = the time the change reached production minus the time of its **first commit**. Take the commit time from Git (authored date), and the production time from the deployment record (here: the time the `deploy` job for the tag finished).
- **Failed deployment recovery time** = the time service was restored minus the time the failed deployment reached production. "Restored" is the time the smoke check passed after the revert was deployed.
- You can also compute **detection time** (from the failed deployment to the failing check) and **request lead time** (from the issue's creation to production).

Using the local rehearsal timeline of the lab as an example: first commit 09:40, deployed 10:45, so change lead time is 65 minutes. The faulty release was deployed at 14:12 and the smoke check failed at 14:20 (detection: 8 minutes). The revert was deployed at 14:47 and the check passed at 14:52, so recovery time is 40 minutes. The request lead time is from 09:00 to 10:45, or 105 minutes. In your real run on GitHub the numbers will differ; the method is the same.

Two honesty notes. First, these are single-change measurements, not DORA metrics for a team: one data point is an illustration, not a trend. Second, the times depend on the evidence: if you do not know when the deploy finished, you cannot compute anything, which is why the workflow's logs matter.

### 4.11 Where each later course deepens one step

| Step | Deepened in |
|---|---|
| Branching, commits, pull requests, review | C09 (Git and collaboration) |
| CI checks, pipelines, artifacts, environments, release strategies | C11 (CI/CD) |
| Packaging the artifact as a container image | C12 (Docker) |
| Infrastructure the artifact runs on | C13 (Terraform), C17-C19 (clouds) |
| Server configuration | C14 (configuration management) |
| Deployment to Kubernetes, GitOps | C15 (Kubernetes) |
| Security scanning, signing, secrets in the pipeline | C21 (DevSecOps) |
| Incidents, rollbacks, blameless review, SLOs | C22 (SRE) |
| Internal platforms and golden paths | C23 (platform engineering) |
| Monitoring and alerts that replace the smoke check | C25 (observability) |

### Key terms

- **Backlog item**: a described, prioritised piece of work, with acceptance criteria.
- **Pull request**: a proposal to merge a branch, where review and checks happen.
- **Branch protection**: Git host rules that require reviews or checks before merge.
- **Release tag**: a permanent name for a commit.
- **Artifact**: the built output that is deployed.
- **Smoke check**: a fast test of the real deployed environment.
- **Revert**: a new commit that undoes an earlier one, preserving history.
- **Roll forward**: fix a problem with a new change instead of undoing the old one.
- **Blameless note**: a short account of an incident that focuses on system causes and actions.
- **Change lead time / recovery time**: the DORA measures from C10-L09, here computed for one change.

## 5. Architecture and working principles

The pipeline in the lab repository is one workflow file, `.github/workflows/pipeline.yml`, which reacts to three events and runs up to three jobs:

```text
 event                         test-and-build   deploy (needs test-and-build)   smoke-live (needs deploy)
 ---------------------------   --------------   -----------------------------   -------------------------
 pull_request                  runs             skipped                         skipped
 push to main                  runs             skipped                         skipped
 push of a tag matching v*     runs, uploads    runs: publish to GitHub Pages   runs: smoke.py against live URL
                               the artifact
```

Walk through the design choices; each one illustrates a principle.

1. **Checks on every proposal** (`pull_request`, push to `main`): fast feedback, and branch protection can require `test-and-build`.
2. **Release is an explicit act** (push a tag): promotion to production is a deliberate, named, traceable decision, even though the steps after it are automated. This is continuous *delivery* in the sense of C10-L06: always releasable, with a push-button release. If every merge to `main` deployed automatically, it would be continuous *deployment*.
3. **Build once, deploy that artifact**: the `deploy` job publishes exactly the artifact uploaded by `test-and-build` for the tag, not a rebuild.
4. **Least privilege**: the workflow starts with `permissions: contents: read`, and only the `deploy` job gets `pages: write` and `id-token: write`, which GitHub Pages deployment needs. No secrets are stored in the repository.
5. **A smoke check against the real URL**: it runs after deployment, in a separate job, so a failing result is visible in the run and clearly attributable to the release.
6. **Everything is code**: the pipeline is a file in the repository, reviewed and versioned like any other change (C10-L07).

**What changed (older tutorials).** GitHub Actions evolves. Older tutorials may show outdated practices: actions pinned to old major versions that run on retired JavaScript runtimes (DEP-38), the `::set-output` workflow command (replace with writing `name=value` to the file named by `$GITHUB_OUTPUT`), `actions/upload-artifact` and `download-artifact` before version 4, `actions/cache` before version 4, and the `ubuntu-20.04` runner image, which is retired (DEP-51; use `ubuntu-latest` or `ubuntu-24.04`). The lab's workflow uses `actions/checkout@v4`, `actions/setup-python@v5`, `actions/upload-pages-artifact@v3` and `actions/deploy-pages@v4`. Newer major versions may exist by the time you read this: check each action's page and update the file, then re-read the logs for warnings.

## 6. Real-world engineering examples

These are illustrative scenarios, not accounts of real companies.

**The quiet failure.** A team's tests are thorough about logic and silent about data. A configuration change, merged on a Tuesday, makes one price field empty. The tests pass, the pipeline deploys, and the shop's menu shows blank prices. A synthetic check that loads the real page every minute finds it within three minutes, the revert goes through the same pipeline and restores the menu in under twenty, and the review's action is a data-validation test. Without the check, the first signal would have been a customer. This is the workflow of the lab at a larger scale.

**Revert, or fix forward?** During an incident a developer proposes a quick forward fix. The on-call engineer asks two questions: do we know the cause, and can the fix be verified before release? Neither is true yet, so they revert (four minutes) and investigate with service restored. Two days later the proper fix goes through a pull request with a new test. The principle: restore first, understand second.

**The release that did not need a meeting.** A team replaces a weekly approval meeting with the pipeline described above: pull request review, required checks, tag-based release, smoke check and a one-click revert. Audit asks for evidence of control: the team shows that every production change links to a reviewed pull request, a check run and a deployment record, with the revert history for the two bad releases that quarter. The evidence is a by-product of the workflow rather than a separate paperwork process.

## 7. Technical demonstration

Two things are demonstrated. Sections 7.1 to 7.4 show the **local rehearsal** (Part A of the lab) that was actually run for this lesson: the commands, the history it produces and the times computed from it. Section 7.5 shows what to look at in **GitHub** for Part B; that part could not be executed when this lesson was written (it needs an account), so treat its descriptions as what to expect and compare with what you actually see.

Commands run in Bash (Linux, macOS, or Git Bash on Windows) with Git and Python 3.12 or newer. The rehearsal uses synthetic timestamps passed to the pipeline stand-in, so durations look realistic.

### 7.1 Set up and release v1.0.0

```bash
cd LAB12_Ship_A_Brewbase_Menu_Change_End_To_End
bash setup.sh
```

```text
pipeline: v1.0.0 deployed; SMOKE OK 4 items with valid prices
Rehearsal repository ready in /home/you/c10-lab12/brewbase-web
```

(`setup.sh` creates a repository from the template, commits it, tags `v1.0.0` and runs the local pipeline stand-in, `tools/pipeline.sh`, which runs the unit tests, builds `dist/`, copies it to `~/c10-lab12/site`, logs the deployment and smoke-checks it.)

### 7.2 One good change and one faulty change

The reference solution performs the steps described in the lab. Its key moves, as commands you could type yourself:

```bash
git switch -c add-oat-cortado
# edit menu.json: add {"id": "oat-cortado", "name": "Oat Cortado", "price": 3.90}
python3 -m unittest discover -s tests        # CI check, locally
git commit -am "Add Oat Cortado to the menu (ISSUE-1)"
git switch main && git merge --no-ff add-oat-cortado
git tag v1.1.0
bash ~/c10-lab12/tools/pipeline.sh deploy v1.1.0 2026-11-16T10:45:00Z 2026-11-16T10:48:00Z
```

```text
pipeline: v1.1.0 deployed; SMOKE OK 5 items with valid prices
```

Then the faulty change (the same steps with `"prize": 4.50` instead of `"price"`), tagged `v1.2.0`:

```text
pipeline: v1.2.0 deployed; SMOKE FAIL Pumpkin Latte shows price '$NaN'
```

Notice that the unit tests passed (nothing stopped the deploy) and the build succeeded, and only the check against the deployed site caught it. This is the realistic gap: what your tests do not cover reaches production.

### 7.3 Revert and recover

```bash
git revert -m 1 HEAD              # HEAD is the merge commit of the faulty change; -m 1 keeps the main-line parent
git tag v1.2.1
bash ~/c10-lab12/tools/pipeline.sh deploy v1.2.1 2026-11-16T14:47:00Z 2026-11-16T14:52:00Z
```

```text
pipeline: v1.2.1 deployed; SMOKE OK 5 items with valid prices
```

The history afterwards (`git log --oneline --graph --decorate`, trimmed):

```text
* 4b9151d  (HEAD -> main) Revert "Merge add-pumpkin-latte"
*   0136b9c  (tag: v1.2.0) Merge add-pumpkin-latte
|\
| * 410a17d  Add Pumpkin Latte
|/
*   c1eab75  (tag: v1.1.0) Merge add-oat-cortado
|\
| * df3a2a9  Add Oat Cortado to the menu (ISSUE-1)
|/
* 1d03da3  (tag: v1.0.0) Initial Brewbase menu page
```

(The hashes will differ on your machine; the tag on the revert is `v1.2.1`.) Two things to see. The bad change is still in the history, followed by its undoing: nothing was erased. And the revert went through the same tag, build, deploy and smoke steps, so the path to production was the one that already had checks. `git revert -m 1` is needed because the commit being reverted is a **merge commit** with two parents; `-m 1` tells Git to treat the first parent (the main line) as the base to return to.

### 7.4 Compute the times

```bash
cat ~/c10-lab12/deployments.log
python3 ~/c10-lab12/tools/lead_time.py ~/c10-lab12
```

```text
2026-11-13T16:10:00Z DEPLOY v1.0.0 1d03da3
2026-11-13T16:12:00Z SMOKE v1.0.0 OK
2026-11-16T10:45:00Z DEPLOY v1.1.0 c1eab75
2026-11-16T10:48:00Z SMOKE v1.1.0 OK
2026-11-16T14:12:00Z DEPLOY v1.2.0 0136b9c
2026-11-16T14:20:00Z SMOKE v1.2.0 FAIL
2026-11-16T14:47:00Z DEPLOY v1.2.1 4b9151d
2026-11-16T14:52:00Z SMOKE v1.2.1 OK
{
  "good_release": "v1.1.0",
  "change_lead_time_minutes": 65,
  "failed_release": "v1.2.0",
  "recovery_release": "v1.2.1",
  "recovery_time_minutes": 40,
  "detection_time_minutes": 8
}
```

Verify by hand, which is the real exercise. First commit of the `v1.1.0` change: 09:40 (authored date, from `git log --format=%aI`). Deployed at 10:45. So 10:45 - 09:40 = **65 minutes**. The failed deployment reached production at 14:12; the smoke check passed after the revert at 14:52. So 14:52 - 14:12 = **40 minutes** recovery, of which the first 8 minutes were detection (14:20 - 14:12) and the other 32 the decision, the revert and the redeployment. If you took the revert's *deployment* time (14:47) as the moment of recovery instead, you would get 35 minutes; the definition has to say which, and here it is "service restored" = the passing check.

### 7.5 What to look at on GitHub (Part B)

On GitHub the same evidence is in different places. These are the places to look, and what you should expect to find (compare with the live UI; names and layout change over time):

| Evidence | Where |
|---|---|
| The issue and its creation time | Issues tab |
| First commit time | Commits list of your branch, or `git log --format=%aI` |
| The pull request, review, checks | Pull requests tab; the Checks section shows `test-and-build` |
| Branch protection effect | A merge button disabled while a required check is running or failed |
| Release tag, deployment | Actions tab: the run for the tag shows three jobs: `test-and-build`, `deploy`, `smoke-live` |
| Deployment time | The finish time of the `deploy` job; the Environments page (`github-pages`) lists deployments |
| Failed smoke check | The `smoke-live` job of the `v1.2.0` run is red, with `SMOKE FAIL ... shows price '$NaN'` in its log |
| The live site | `https://<your-user>.github.io/brewbase-web/` |

The Actions run list is also available on the command line with the GitHub CLI (`gh run list`), if you have it installed; the exact output columns depend on the version, so I do not show it here. If you prefer to avoid the CLI, the UI timestamps are enough: you need the first commit time, the finish time of the `deploy` job of each tag, and the finish time of `smoke-live` after the revert.

## 8. Hands-on lab

**Lab C10-LAB12: Ship a Brewbase menu change end to end** (saas-free, Free on a public GitHub repository). **Part A** (about 30 minutes, offline) rehearses the whole loop in a local repository with a local stand-in for the pipeline and checks it with `check.sh`. **Part B** (about 120 minutes) is the real exercise: create a public repository from the provided template (the Brewbase web front end with a GitHub Actions pipeline that tests, builds and publishes to GitHub Pages), create an issue, implement the menu change through a pull request, tag a release and watch it deploy; ship a deliberately faulty change, detect it with the smoke check, revert it and write a five-line blameless note. Success: two change deployments and one revert deployment visible in the Actions history, and lead time and recovery time computed from timestamps. The README has the full steps and troubleshooting.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Pull request checks never start | Workflows disabled in a fork or new repository | Open the Actions tab and enable workflows |
| Required check does not appear in branch protection | The workflow has not run yet | Run it once, then add the check `test-and-build` |
| Pages deployment fails | Pages source not set to "GitHub Actions" | Repository Settings, Pages, Source: GitHub Actions |
| Tag pushed but no deployment | The tag does not match `v*`, or was created locally and not pushed | `git push origin v1.1.0` |
| `git revert` on a merge says "mainline was not specified" | Missing `-m 1` | `git revert -m 1 <merge-commit>` |
| Revert blocked by branch protection | Direct pushes to `main` forbidden | Open the revert as a pull request |
| Lead time computed larger than expected | Used the issue creation time or the merge time | Use the first commit's authored time (and report request lead time separately) |
| Recovery time confusing | Mixed detection, revert and redeploy times | Define the end as "smoke check passed" and say so |
| Warnings about deprecated Node runtimes or actions | Old action versions | Update to the latest major version of each action (see the "What changed" note) |
| Faulty change not caught | The smoke check or the fault was written differently | Make the price key `prize` and run `python3 smoke.py dist` locally |

## 10. Best practices

- Keep branches short-lived and pull requests small; one change per PR.
- Write acceptance criteria before the code.
- Require automated checks on `main`, and use review where a human adds information.
- Build once per tag and deploy that artifact.
- Check the real environment after every deployment (a smoke check) and let monitoring cover the time between deployments.
- Prefer a revert through the same pipeline when the cause is not fully understood.
- Never rewrite shared history to hide a mistake.
- Write the blameless note while the facts are fresh, and turn its action into a backlog item.
- Record timestamps as evidence: they are how you compute lead time and recovery time.

## 11. Knowledge check

1. **Multiple choice.** In this lesson's pipeline, pushing a tag that starts with `v` triggers publication. Which term best describes this arrangement? (a) Continuous integration only (b) Continuous delivery with an explicit release step (c) Continuous deployment of every commit (d) A manual deployment
2. **Scenario.** The unit tests pass, the build succeeds, the deployment completes, and customers see `$NaN` prices. Name the step that caught it in the lab, and the follow-up item you would add to the backlog.
3. **Calculation.** The first commit of a change was at 08:50. Its pull request was merged at 11:20. The `deploy` job for the tag finished at 12:10. What are the change lead time, and the time the change spent after merge before reaching production? A faulty release reached production at 15:00, the check failed at 15:06, and the revert's smoke check passed at 15:41. What are the detection time and the recovery time?
4. **Conceptual.** Why is a revert generally preferable to `git reset --hard` followed by a force push on a shared main branch?
5. **Practical.** The command `git revert <merge-commit>` fails. What is the likely error and what is the fixed command?
6. **Scenario.** A teammate suggests deploying every merge to `main` straight to production with no tag. Which practice changes, what does the team gain and what risks must it address first?
7. **Conceptual.** Fill in the table for steps 4 (CI checks), 7 (deployment) and 10 (blameless note): practice, tool category, evidence.
8. **Conceptual.** What makes a blameless note actually blameless, and why does the last line have to be an action that changes the system?

Answers are in `exercises/L12_answers.md`.

## 12. Practical assignment

**Assignment: your own change, your own numbers.** Complete Part B of the lab with a change of your own choice (a different menu item and a different deliberate fault, for example a missing price, or a price key spelled differently; note that a duplicated id fails the unit tests, so it would not show the gap) and produce a one-page **evidence pack** containing:

1. Links or screenshots for each of the 11 steps of the table in section 4.2, one line each naming the practice and the evidence.
2. Your calculation of change lead time, detection time and recovery time, with the timestamps you used and their source in the GitHub UI or Git.
3. Your five-line blameless note, and the follow-up backlog item.
4. One improvement to the pipeline, justified with something you observed (for example "move a price check into the unit tests: the fault would have failed the pull request and saved 40 minutes of recovery").

**Acceptance criteria:** the Actions history shows two change deployments and one revert deployment; the times in the pack are consistent with the timestamps; the note has five lines and names no person; the improvement is specific and justified. Hints in `exercises/L12_hints.md`, solution in `exercises/L12_solution.md`.

## 13. Lesson summary

- One change touches eleven steps; each practice leaves evidence the next step or the next person uses.
- Trunk-based development, small pull requests, required checks and branch protection keep `main` releasable.
- A tag names a release; the pipeline builds the artifact once and deploys it; deploying and releasing are not always the same.
- A smoke check against the real environment gives fast feedback that tests on the build machine cannot.
- Recover by reverting through the same pipeline when the cause is not clear; keep history honest.
- A blameless note ends in a system change, which becomes a backlog item and closes the loop.
- Change lead time runs from first commit to production; recovery time from the failed deployment to restored service; define your clock and compute from timestamps.
- Later courses deepen each step; the loop stays the same.

## 14. Further learning

All optional.

- **Trunk Based Development** (Paul Hammant and contributors): the reference on the branching model used in this lesson. https://trunkbaseddevelopment.com/
- **Continuous Integration** (Martin Fowler): the canonical article behind the checks-on-every-change practice. https://martinfowler.com/articles/continuousIntegration.html
- **Continuous Delivery** (Jez Humble): deployment pipelines and release practices. https://continuousdelivery.com/
- **The Twelve-Factor App**: configuration and build/release/run separation, relevant to "build once, deploy many". https://12factor.net/
