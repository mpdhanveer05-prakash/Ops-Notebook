---
id: C09-L12
course: C09
module: C09-M5
title: Branching strategies
level: intermediate
type: mixed
estimated_minutes: 105
prerequisites: [C09-L10]
environment: local
cost: "Free"
tools: ["Git 2.4x", "nano or VS Code"]
diagrams: [C09-D12]
labs: [C09-LAB12]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Branching strategies

## 1. Lesson introduction

A branching strategy is a team agreement: which branches exist, how long they live, who can push to them, and how work flows from a developer's laptop to production. The choice affects how often integration happens, how painful conflicts are, how fast the team can deliver a hotfix, and what DORA metrics look like.

Brewbase's team is growing from two to eight engineers. The team lead needs to choose a strategy before the team scales. This lesson compares the four most common strategies, runs the same set of features and a hotfix through two of them, and produces a justified recommendation.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Branch, merge, rebase, cherry-pick, tag | [C09-L04](L04_Branches_And_Merging.md)–[C09-L10](L10_Tags_Releases_And_Semantic_Versioning.md) |
| Push and pull with remotes | [C09-L07](L07_Remotes_Clone_Fetch_Pull_And_Push.md) |

**Self-check:** What is a feature flag, and why does trunk-based development rely on it?

## 3. Learning objectives

After this lesson you will be able to:

1. **Describe** trunk-based development, GitHub flow, GitLab flow and Gitflow.
2. **Explain** how each strategy affects integration frequency and delivery performance.
3. **Recommend** and justify a strategy for a given team and release model.
4. **Simulate** the same features and a hotfix in two strategies and compare the resulting graphs.

## 4. Conceptual explanation

### 4.1 Trunk-based development

One long-lived branch (`main` or `trunk`). Feature branches live for at most a day or two. Engineers integrate to trunk multiple times per day. Features not ready for production are hidden behind **feature flags** (code-level switches) rather than being kept on a long branch.

- Integration: continuous; merge conflicts are rare and small.
- Release: from trunk at any time (the trunk is always releasable).
- Hotfix: commit directly to trunk (or a very short-lived hotfix branch).
- Requires: CI pipeline on every commit; feature flags for incomplete work.
- Best for: teams doing continuous delivery; web services; SaaS products.

### 4.2 GitHub flow

One long-lived branch (`main`) plus short-lived feature branches. Every change goes through a pull request. Main is always deployable. No explicit develop branch.

```text
main ──────────────────────────────────────────────────────────
         \feature/A/      \feature/B/
          └──────┘  PR     └────┘  PR
```

- Simpler than Gitflow; similar to trunk-based but typically allows slightly longer feature branches.
- Best for: teams that deploy frequently; open-source projects; small-to-medium web services.

### 4.3 GitLab flow

Extends GitHub flow with **environment branches** (or release branches) downstream from main:

```text
feature → main → pre-production → production
```

A commit flows downstream only when it has passed the previous environment's gates. Useful when the team has staging/QA environments with explicit promotion steps.

### 4.4 Gitflow

Five branch types: `main`, `develop`, `feature/*`, `release/*`, `hotfix/*`.

```text
main:    ──A─────────────────────────────v1.0.0────────v1.0.1──
            \                                 /              /
develop:    ─B──────────────────────────RC───/              /
               \feature/x/ \feature/y/                     /
                └──────┘   └────┘                         /
hotfix:                                               ───H/
```

- Develop is the integration branch for features.
- Release branches stabilise before merging to main and tagging.
- Hotfix branches fix production bugs directly from main.
- More overhead; more branches; suited for products with **long release cycles** (versioned desktop software, mobile apps, firmware).
- Not well-suited for continuous delivery.

### 4.5 Merge queues

A **merge queue** (GitHub, GitLab) serialises pull requests: each is rebased onto the queue and CI must pass before the actual merge. This prevents "passes CI on its own but breaks main after a concurrent merge". Merge queues effectively enforce trunk-based discipline at the platform level.

### Key terms

| Term | Meaning |
|---|---|
| Feature flag | A code-level switch that enables or disables a feature at runtime without a deployment |
| Merge queue | A platform queue that tests each PR on top of the current main before merging |
| DORA metrics | Deployment Frequency, Lead Time, Change Failure Rate, Time to Restore — industry benchmarks for delivery performance |
| Gitflow | A branching model with five branch types suited for versioned, infrequently-released products |
| Trunk-based development | All engineers integrate to one main branch continuously; feature flags hide incomplete work |

## 5. Architecture and working principles

### 5.1 Four strategies compared

```mermaid
%% C09-D12 Trunk-based, GitHub flow and Gitflow compared
flowchart TB
    subgraph TBD["Trunk-based development"]
        T_main["main (trunk)\nalways releasable"]
        T_f1["feature (< 1 day)"]
        T_f2["feature (< 1 day)"]
        T_f1 -->|"PR + CI"| T_main
        T_f2 -->|"PR + CI"| T_main
    end
    subgraph GHF["GitHub flow"]
        G_main["main\nalways deployable"]
        G_f1["feature/A (days)"]
        G_f2["feature/B (days)"]
        G_f1 -->|"PR"| G_main
        G_f2 -->|"PR"| G_main
    end
    subgraph GFF["Gitflow"]
        GF_main["main (releases only)"]
        GF_dev["develop"]
        GF_f1["feature/X"]
        GF_rel["release/1.0"]
        GF_hf["hotfix/1.0.1"]
        GF_f1 --> GF_dev
        GF_dev --> GF_rel
        GF_rel --> GF_main
        GF_hf --> GF_main
        GF_hf --> GF_dev
    end
```

*Figure C09-D12: three branching strategies side by side. Trunk-based is the simplest; Gitflow is the most structured.*

### 5.2 Strategy and delivery performance

The DORA research (Google/DORA State of DevOps reports) consistently finds that **high-performing teams use trunk-based development or GitHub flow with short-lived branches**. The correlation is not causation — trunk-based development enables CI, which enables fast feedback, which reduces batch size, which reduces risk. Teams using Gitflow tend to have longer lead times and higher change failure rates, though Gitflow is not the cause: it correlates with longer release cycles which correlate with riskier releases.

Choosing Gitflow for a web service deployed continuously is a code smell: the ceremony of develop, release and hotfix branches adds friction without adding value. Choosing trunk-based for a versioned firmware product shipped on physical hardware is also wrong: you need explicit release branches to support multiple deployed versions.

## 6. Real-world engineering examples

**The startup that chose Gitflow for a web app.** A ten-person startup copied Gitflow from a tutorial without asking why. After six months they had a `develop` branch 40 commits ahead of main, three stale feature branches, and a release branch that was merged but never deleted. Conflicts during release stabilisation were frequent. They switched to GitHub flow: one week to migrate, eight months of faster releases.

**The embedded firmware team on trunk-based.** An IoT company tried trunk-based development for firmware running on devices that cannot be updated over the air. A feature flag for a half-implemented sensor protocol reached production on 50,000 devices when the flag accidentally defaulted to `true` in a configuration merge. They moved to Gitflow for the firmware product and kept trunk-based for their cloud dashboard.

## 7. Technical demonstration

### 7.1 GitHub flow in practice

```bash
git switch -c feature/retry-logic
# work, commit
git push -u origin feature/retry-logic
gh pr create --title "feat: add retry logic" --base main
# review, merge
git switch main && git pull
git branch -d feature/retry-logic
```

Total branch lifetime: 1-3 days. Main is deployable after every merge.

### 7.2 Gitflow for a versioned release

```bash
git switch develop
git switch -c feature/new-report
# work, commit
git switch develop && git merge --no-ff feature/new-report
git branch -d feature/new-report

# Start a release
git switch -c release/1.2 develop
# version bump commit, QA fixes
git switch main && git merge --no-ff release/1.2
git tag -a v1.2.0 -m "Release v1.2.0"
git switch develop && git merge --no-ff release/1.2
git branch -d release/1.2
```

### 7.3 Hotfix comparison

| Strategy | Hotfix path |
|---|---|
| Trunk-based | Commit to trunk; CI deploys; no branch needed (or a 1-commit branch) |
| GitHub flow | Branch from main, PR, merge, deploy |
| Gitflow | Branch from main, merge to main (tag), merge to develop |

## 8. Hands-on lab

The full lab is in [`../labs/LAB12_Same_Work_Two_Strategies/README.md`](../labs/LAB12_Same_Work_Two_Strategies/README.md).

- **Objective:** execute three features and one hotfix scenario twice — once with trunk-based development (feature flags) and once with Gitflow — then compare the graphs and document a recommendation.
- **Environment:** local; free; 50–65 minutes.
- **Validation:** both repositories match the scenario and a one-page recommendation is written.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Long-lived feature branch with many conflicts at merge time | Branches not updated from main frequently | Rebase onto main every day; integrate in small steps |
| `develop` is always "behind" main | Hotfixes merged to main but not back-ported to develop | Gitflow requires merging hotfixes to both main and develop; automate or add a checklist |
| Stale release branches accumulate | Branches not deleted after merge | Configure branch deletion on merge; `git fetch --prune` |
| Feature flag left on after feature is fully shipped | No process to remove flags | Track flags as issues; plan removal in the sprint after the feature is confirmed stable |

## 10. Best practices

- **Choose the simplest strategy that fits the release model.** Trunk-based for continuous delivery; GitHub flow for teams with slightly longer feature work; Gitflow only for explicitly versioned infrequently-released products.
- **Document the choice** in CONTRIBUTING.md so every new engineer understands which branches exist and why.
- **Enforce short-lived branches** (< 2 days for trunk-based, < 1 week for GitHub flow) with team agreement or CI reminders.
- **Review the strategy annually.** A team that grew from 2 to 20 people, or that changed its release cadence, may need a different strategy.

## 11. Knowledge check

1. **(Multiple choice)** Trunk-based development relies on feature flags primarily because:
   a) They are required by CI pipelines. *b) They allow incomplete features to be integrated without being visible to users. c) They speed up merge operations. d) They replace release branches.
   - Correct: **b**

2. **(Multiple choice)** GitLab flow extends GitHub flow by adding:
   a) A develop branch. b) Feature flags. *c) Environment or release branches downstream from main. d) Mandatory code signing.
   - Correct: **c**

3. **(Multiple choice)** In Gitflow, a hotfix branch is created from:
   *a) `main` b) `develop` c) The latest feature branch d) A release branch
   - Correct: **a**

4. **(Multiple choice)** A merge queue:
   a) Slows down merging by requiring a human in the loop. *b) Tests each PR rebased onto the current state of main before merging, preventing integration failures. c) Is only available in Gitflow. d) Requires a paid platform plan on all three platforms.
   - Correct: **b**

5. **(Multiple choice)** A team deploys their web service 15 times per day. Which branching strategy is most appropriate?
   a) Gitflow. b) GitLab flow with environment branches. *c) Trunk-based development or GitHub flow. d) Release branches only.
   - Correct: **c**

6. **(Scenario)** A team using GitHub flow merges a feature branch but the CI passed because the branch was tested in isolation. Main is now broken. What process improvement prevents this?
   - A merge queue or required CI on the merge target. With a merge queue, the branch is rebased onto the current main and CI runs on the combined result before the merge. Without a queue, requiring status checks (C09-L13) only tests the branch alone.

7. **(Practical)** Write the Gitflow command sequence to create a release branch from develop, make a version bump commit, merge to main and tag.
   - `git switch -c release/1.2 develop` → version bump commit → `git switch main && git merge --no-ff release/1.2` → `git tag -a v1.2.0 -m "Release v1.2.0"` → `git switch develop && git merge --no-ff release/1.2`.

8. **(Scenario)** A startup has a mobile app released to app stores monthly and a web dashboard deployed every few hours. Should they use the same branching strategy for both? Why?
   - No. The mobile app needs Gitflow (or at least release branches) because store releases are versioned and multiple versions may be in use simultaneously. The web dashboard benefits from trunk-based or GitHub flow because it deploys frequently and does not need to maintain multiple versions. Teams often use different strategies in the same organisation for different products.

Answers with explanations: [`../exercises/L12_answers.md`](../exercises/L12_answers.md)

## 12. Practical assignment

**Write a branching strategy recommendation for Brewbase.** Brewbase has eight engineers, deploys the web front end multiple times per day, and ships the `.NET` inventory API as a versioned package to enterprise customers quarterly.

1. Write a `docs/branching-strategy.md` recommending different strategies for the web front end and the inventory API. Justify each choice with at least two reasons.
2. Simulate the web front end strategy for one week: three feature branches and one hotfix, using the approach you recommended. Record the `git log --graph --oneline` output.
3. Write one paragraph on what changes if the team adopts a merge queue on GitHub.

Hints: [`../exercises/L12_hints.md`](../exercises/L12_hints.md) · Solution: [`../exercises/L12_solution.md`](../exercises/L12_solution.md)

## 13. Lesson summary

- **Trunk-based development**: one main branch; short-lived feature branches; feature flags for incomplete work; maximum integration frequency.
- **GitHub flow**: main plus short-lived feature branches; every change via PR; main is always deployable.
- **GitLab flow**: adds environment or release branches downstream from main for staged promotion.
- **Gitflow**: five branch types; suited for versioned products with long release cycles; adds friction for continuous delivery.
- Choose the simplest strategy that fits the release model; document it; enforce short branch lifetimes.
- Merge queues enforce trunk-based discipline at the platform level.

## 14. Further learning

Optional. This lesson is complete without these.

- [Trunk-Based Development](https://trunkbaseddevelopment.com/) (Paul Hammant): the definitive reference.
- [A successful Git branching model](https://nvie.com/posts/a-successful-git-branching-model/) (Vincent Driessen): the original Gitflow post, with his 2020 note on when not to use it.
- [DORA State of DevOps Report](https://cloud.google.com/devops/state-of-devops): delivery performance research including branching strategy correlations.
- [Atlassian: comparing workflows](https://www.atlassian.com/git/tutorials/comparing-workflows): side-by-side comparison with diagrams.
