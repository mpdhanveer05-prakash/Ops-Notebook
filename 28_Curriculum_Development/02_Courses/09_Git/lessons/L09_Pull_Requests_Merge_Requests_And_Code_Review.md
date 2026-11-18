---
id: C09-L09
course: C09
module: C09-M3
title: Pull requests, merge requests and code review
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C09-L08]
environment: saas-free
cost: "Free personal accounts; uses repositories from C09-LAB08; no payment card"
tools: ["Git 2.4x", "gh CLI", "glab CLI"]
diagrams: [C09-D09]
labs: [C09-LAB09]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Pull requests, merge requests and code review

## 1. Lesson introduction

A pull request (PR) or merge request (MR) is the central collaboration unit on every hosted Git platform. It is not a Git feature — it is a platform feature built on top of Git: a proposed merge of one branch into another, with a discussion thread, line-level comments, review approvals, and the ability to run automated checks before merging.

For the Brewbase team, every change to production configuration goes through a PR. This lesson runs the full lifecycle on all three platforms, covering how to review effectively, how to keep a long-running request up to date and how each platform's merge methods affect the resulting history.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Push branches to GitHub, GitLab and Bitbucket Cloud | [C09-L08](L08_GitHub_GitLab_And_Bitbucket_Cloud_Compared.md) |
| Rebase a branch onto main | [C09-L06](L06_Rebasing_Cherry_Picking_And_Clean_History.md) |

**Self-check:** What is the difference between a draft pull request and a regular pull request?

## 3. Learning objectives

After this lesson you will be able to:

1. **Run** a change through the full PR/MR lifecycle on each platform.
2. **Review** a change with line comments, suggestions and approvals.
3. **Choose** a merge method and predict the resulting history.
4. **Keep** a request up to date as the target branch moves.

## 4. Conceptual explanation

### 4.1 The PR/MR lifecycle

```text
branch → push → open → review → update → approve → merge → delete branch
```

1. **Branch**: create a short-lived branch from main.
2. **Push**: push commits to the remote.
3. **Open**: create the PR/MR on the platform; write a description that links to an issue.
4. **Review**: reviewers read the diff, leave line comments and suggestions.
5. **Update**: the author addresses feedback with new commits (or force-push if squashing).
6. **Approve**: reviewers who are satisfied click Approve.
7. **Merge**: the author or a maintainer merges using the team's chosen merge method.
8. **Delete**: the platform offers to delete the source branch; do it.

### 4.2 Draft PRs and MRs

A **draft pull request** (GitHub) or **draft merge request** (GitLab) signals that the work is not ready for review. It can receive early feedback, run CI, and block accidental merges. Mark it ready when the work is done.

### 4.3 Descriptions, issues and closing keywords

A good PR description answers:
- **What** changed and **why**.
- **How** to test it.
- Any **risks** or follow-up needed.

Closing keywords (`Fixes #42`, `Closes #42`, `Resolves PROJ-123`) automatically close the linked issue when the PR merges. This keeps the issue tracker clean without manual work.

### 4.4 Reviewing: line comments and suggested changes

Clicking a line number in the diff opens a comment box. A **suggestion** (```` ```suggestion ``` ````) proposes a specific replacement text the author can apply with one click. Use suggestions for small edits; use regular comments for questions or discussion.

A reviewer finishes by clicking:
- **Comment**: leave feedback without a formal verdict.
- **Request changes**: block the merge until the author resolves the feedback.
- **Approve**: signal that the reviewer is satisfied.

### 4.5 Merge methods and their effect on history

| Method | Available on | Resulting history |
|---|---|---|
| Merge commit | All three platforms | Preserves feature branch commits; adds a merge commit; non-linear |
| Squash and merge | GitHub, GitLab (squash), Bitbucket | All feature commits become one commit on main; linear |
| Rebase and merge | GitHub, GitLab (fast-forward) | Feature commits replayed on main; linear; no merge commit |
| Fast-forward only | GitLab, Bitbucket | Merge only if no divergence; rebase required first |

Each team should choose one method and apply it consistently. The lesson lab uses a different method on each platform so you observe all outcomes.

### Key terms

| Term | Meaning |
|---|---|
| Pull request / Merge request | A platform-level request to merge a branch; includes discussion, review and CI status |
| Draft PR/MR | A PR/MR marked as not ready for review; blocks accidental merges |
| Closing keyword | Words in the PR description that automatically close an issue on merge |
| Suggestion | A line comment proposing a specific text change the author can apply with one click |
| Squash merge | Combining all feature-branch commits into one commit on the target branch |

## 5. Architecture and working principles

### 5.1 Pull request lifecycle

```mermaid
%% C09-D09 Pull request lifecycle
stateDiagram-v2
    [*] --> Draft: open as draft
    [*] --> Open: open ready
    Draft --> Open: mark ready
    Open --> ChangesRequested: reviewer requests changes
    ChangesRequested --> Open: author pushes update
    Open --> Approved: reviewer approves
    Approved --> Merged: author/maintainer merges
    Merged --> [*]
    Open --> Closed: abandoned
    Closed --> [*]
```

*Figure C09-D09: pull request lifecycle from draft to merged.*

After merging, the platform offers to delete the source branch. Always do this. Stale branches accumulate and confuse `git branch -vv` and the platform's branch list.

### 5.2 Keeping a PR up to date

When main moves while your PR is open, the platform shows "this branch is out of date". Two strategies:

- **Merge from main**: creates a merge commit on the feature branch; the PR diff becomes harder to read.
- **Rebase**: replays the feature commits on the latest main; the PR diff stays clean; requires a force-push.

Prefer rebase for small PRs; merge from main for very long-running branches where force-push would disrupt collaborators who have checked out the branch.

## 6. Real-world engineering examples

**The 15-minute review.** A Brewbase engineer opened a PR for a timeout change with a one-line description. The reviewer spent 10 minutes figuring out what the PR was for before they could start reviewing. The team adopted a PR template (C09-L13) that requires: a one-sentence summary, a "how to test" section and a "risks" section. Average review time dropped from 25 minutes to 12 minutes.

**The squash debate.** GitHub's default "Squash and merge" button combined 23 feature-branch commits into one. The engineering lead noticed that `git bisect` could no longer isolate bugs to individual changes within a feature. The team switched to "Merge commit" for features (preserving the graph) and "Squash" only for single-change PRs like documentation updates and dependency bumps.

## 7. Technical demonstration

### 7.1 Create a PR on GitHub with the gh CLI

```bash
git switch -c feature/add-healthcheck
echo "healthcheck: /api/health" >> config.yml
git add config.yml && git commit -m "feat(config): add healthcheck endpoint"
git push -u github feature/add-healthcheck
gh pr create --title "feat(config): add healthcheck endpoint" \
  --body "Fixes #3. Adds the healthcheck endpoint to the orders-api config. Test: curl http://localhost:3000/api/health" \
  --base main --head feature/add-healthcheck
```

```text
https://github.com/asha/brewbase-ops/pull/4
```

### 7.2 Review and suggest a change

```bash
# As reviewer (second account or study partner):
gh pr checkout 4
# ... review the diff ...
gh pr review 4 --comment --body "Line 3: consider adding a timeout. See suggestion."
gh pr review 4 --approve
```

### 7.3 Merge with squash

```bash
gh pr merge 4 --squash --delete-branch
git switch main && git pull
git log --oneline -3
# the feature is one commit on main
```

### 7.4 Create a MR on GitLab with the glab CLI

```bash
git push -u gitlab feature/add-healthcheck
glab mr create --title "feat(config): add healthcheck endpoint" \
  --description "Closes #3. Adds healthcheck to orders-api config." \
  --source-branch feature/add-healthcheck --target-branch main
```

## 8. Hands-on lab

The full lab is in [`../labs/LAB09_The_Same_Change_Through_Three_Review_Flows/README.md`](../labs/LAB09_The_Same_Change_Through_Three_Review_Flows/README.md).

- **Objective:** open one PR on GitHub, one MR on GitLab and one PR on Bitbucket Cloud; review each with a second account or study partner; respond with fixup commits; merge with a different merge method each time.
- **Environment:** saas-free; free personal accounts; uses repositories from LAB08; 55–70 minutes.
- **Validation:** three merged requests with resolved threads and a written comparison of how each merge method shaped main.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| PR shows "conflicts" on the platform | main moved since the branch was pushed | Rebase locally and force-push: `git rebase main && git push --force-with-lease` |
| "Required review" blocking merge but no reviewer | Branch protection requires a review (C09-L13) | Add a reviewer; on a personal repository, check if branch protection is set |
| Closing keyword did not close the issue | Keyword typo or wrong issue number | PR must be merged into the **default** branch; `Fixes` not `Fix` |
| Squash merge lost individual commit messages | Expected — squash combines all commits | Use merge commit if individual commit history matters for bisect |
| Draft PR received an accidental approve | Reviewer approved before seeing "draft" badge | Convert back to draft; on GitHub the approval is cleared automatically |

## 10. Best practices

- **Write a useful description** every time: what, why, how to test, risks. Use a template (C09-L13).
- **Keep PRs small.** A PR that touches fewer than 400 lines of diff gets reviewed more carefully and merged faster.
- **Use closing keywords** to link to issues so the tracker stays accurate.
- **Use suggestions** for small edits; they are one-click for the author and keep the conversation clean.
- **Choose one merge method per repository** and configure it as the only option in branch settings (C09-L13).
- **Delete the source branch after merge** every time.

## 11. Knowledge check

1. **(Multiple choice)** A "squash and merge" on GitHub:
   a) Rebases the feature branch onto main. *b) Creates one commit on main containing all the feature-branch changes. c) Creates a merge commit with two parents. d) Deletes the feature branch commits permanently.
   - Correct: **b**

2. **(Multiple choice)** A draft pull request:
   a) Cannot receive CI runs. b) Cannot receive comments. *c) Signals the work is not ready for review and blocks accidental merging. d) Is only available on GitLab.
   - Correct: **c**

3. **(Multiple choice)** The closing keyword `Fixes #42` in a PR description:
   a) Closes issue 42 immediately when the PR is opened. *b) Closes issue 42 automatically when the PR is merged into the default branch. c) Links to issue 42 without closing it. d) Is only recognised by GitHub.
   - Correct: **b**

4. **(Multiple choice)** A reviewer clicks "Request changes". What happens?
   a) The PR is closed. b) The branch is deleted. *c) The merge is blocked until the reviewer dismisses the review or approves. d) The author receives an email and the PR continues.
   - Correct: **c**

5. **(Multiple choice)** On GitLab, the equivalent of "Squash and merge" is:
   *a) Squash commits. b) Fast-forward merge. c) Rebase and merge. d) Merge commit.
   - Correct: **a**

6. **(Practical)** Write the `gh` CLI command to create a PR from `feature/timeout` targeting `main` with the title "feat: increase timeout".
   - `gh pr create --title "feat: increase timeout" --base main --head feature/timeout`

7. **(Scenario)** A PR has been open for two weeks and main has moved on significantly. The platform shows "conflicts". What two strategies can resolve this, and what are the trade-offs?
   - Merge from main: creates a merge commit on the feature branch; easier for collaborators but pollutes the diff. Rebase: clean linear history; requires force-push; disruptive if others have checked out the branch.

8. **(Practical)** Write the `gh` command to merge PR #7 with squash and delete the branch.
   - `gh pr merge 7 --squash --delete-branch`

Answers with explanations: [`../exercises/L09_answers.md`](../exercises/L09_answers.md)

## 12. Practical assignment

**Run the Brewbase review workflow.** Using the repositories from LAB08:

1. On GitHub: open a PR for a change to `config/orders-api.yml` (add a retry count field). Have a reviewer (second account or study partner) leave a suggestion, apply it with one click, and merge with squash.
2. On GitLab: open an MR for the same change on `config/inventory-api.yml`. Use merge commit (not squash).
3. On Bitbucket: open a PR for a change to `scripts/health.sh`. Use rebase (fast-forward).
4. Write a one-paragraph comparison (committed to `docs/merge-methods.md`) explaining how each merge method affected `git log --oneline` on main.

Hints: [`../exercises/L09_hints.md`](../exercises/L09_hints.md) · Solution: [`../exercises/L09_solution.md`](../exercises/L09_solution.md)

## 13. Lesson summary

- A PR/MR is a platform feature that wraps a branch merge with discussion, line comments, suggested changes, review approvals and CI status.
- The lifecycle: branch → push → open → review → update → approve → merge → delete branch.
- Draft PRs/MRs signal "not ready" and block accidental merges.
- Closing keywords (`Fixes #42`) close linked issues when the PR merges into the default branch.
- Merge methods: merge commit (preserves history), squash (one commit on main), rebase (linear, no merge commit). Choose one per repository.
- Keep PRs small and descriptions useful.

## 14. Further learning

Optional. This lesson is complete without these.

- [GitHub Docs: about pull requests](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/proposing-changes-to-your-work-with-pull-requests/about-pull-requests)
- [GitLab Docs: merge requests](https://docs.gitlab.com/ee/user/project/merge_requests/)
- [Google Engineering Practices: code review](https://google.github.io/eng-practices/review/): the reviewer's and author's guides.
