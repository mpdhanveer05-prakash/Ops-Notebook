---
id: C09-L15
course: C09
module: C09-M5
title: Team workflow rehearsal
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C09-L13, C09-L11]
environment: saas-free
cost: "Free personal account on GitHub or GitLab.com; the bot uses a second free account or a token the learner creates; no payment card"
tools: ["Git 2.4x", "gh CLI", "glab CLI", "teammate-bot script (provided)"]
diagrams: []
labs: [C09-LAB15]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Team workflow rehearsal

## 1. Lesson introduction

Knowing individual Git commands is not enough. Teams fail not because engineers cannot rebase but because they do not know what to do when a teammate force-pushes over a shared branch, when a bad merge breaks main, or when a release branch is accidentally deleted. These situations require calm, a plan, and the right tools.

This lesson is a full rehearsal. A teammate-bot script simulates a week of real team activity — features, reviews, a force-push accident and a bad merge. You run the full workflow under the protected-branch rules from C09-L13, recover from the accidents, and produce the repository artefacts that project P03 requires.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Configure branch protection, CODEOWNERS, templates, signed commits | [C09-L13](L13_Protecting_Repositories_Rules_Owners_Templates_And_Signed_Commits.md) |
| Recover commits from the reflog, bisect, revert merges | [C09-L11](L11_Undoing_Mistakes_Restore_Revert_Reset_Reflog_And_Bisect.md) |

**Self-check:** A hosted platform does not expose the server's reflog. If a teammate force-pushes and overwrites your work on a shared branch, what sources can you use to recover the lost commits?

## 3. Learning objectives

After this lesson you will be able to:

1. **Run** a complete team workflow under protected-branch rules.
2. **Recover** from a teammate's force-push using local reflog and other clones.
3. **Revert** a bad merge on a protected main through a pull request.
4. **Produce** the repository artefacts project P03 requires.

## 4. Conceptual explanation

### 4.1 The full protected workflow

Under the rules from C09-L13, the typical flow for every change is:

1. Create an issue (or be assigned one).
2. Branch from main: `git switch -c feat/ISSUE-NNN-short-description`.
3. Commit using Conventional Commits; sign commits.
4. Push and open a PR. The PR description uses the template and includes a closing keyword.
5. CI runs (or is simulated). A reviewer from CODEOWNERS is auto-assigned.
6. Reviewer leaves comments; author pushes updates.
7. Reviewer approves; author (or maintainer) merges via the team's chosen merge method.
8. Delete the source branch.
9. For releases: tag with an annotated tag; create a release on the platform.

### 4.2 Recovering from a force-push

Hosted platforms (GitHub, GitLab, Bitbucket Cloud) do not expose the server-side reflog to regular users. When a teammate force-pushes and overwrites work on a shared branch, the recovery sources are:

1. **Your local reflog:** if you had fetched the branch before the force-push, your local `origin/feature/X@{1}` reference may still point at the lost commits.
2. **Other clones:** any engineer who had fetched the branch before the force-push still has the objects in their `.git/objects/`.
3. **The platform's activity view / audit log:** GitHub shows a force-push event in the branch activity; you can find the old tip SHA from there, then `git fetch origin <sha>` or ask the teammate who has it locally.

```bash
# Your local reflog for a remote-tracking branch
git reflog show origin/feature/broken
# If old SHA appears:
git fetch origin <old-sha>
git switch -c recovery/feature-broken FETCH_HEAD
```

### 4.3 Reverting a bad merge on protected main

You cannot `git reset --hard` on a protected branch; that would require a force-push. The correct approach:

1. Identify the merge commit: `git log --oneline --merges -5`.
2. `git revert -m 1 <merge-commit-hash>` — this creates a new commit that undoes the merge. `-m 1` means "parent 1 is the mainline" (C09-L11).
3. Push the revert commit to a branch and open a PR.
4. After the PR is reviewed and merged, main is clean without any force-push.

### 4.4 Release and hotfix under rules

The release flow under branch protection is:

1. Tag main: `git tag -a v1.0.0 -m "..."` and push the tag.
2. Create a GitHub/GitLab Release from the tag.
3. For a hotfix: branch from the release tag, fix, PR to `release/1.0`, merge (requires a reviewer), tag `v1.0.1`, cherry-pick to main via PR.

The PR requirement adds one review round-trip to each step. Plan for it in incident timelines.

### Key terms

| Term | Meaning |
|---|---|
| Closing keyword | `Fixes #NNN` in a PR description; closes the issue when the PR merges |
| Force-push recovery | Using local reflogs, other clones or the platform's activity log to find lost SHA-1s |
| Revert merge | `git revert -m 1 <hash>`: creates a commit that undoes a merge without rewriting history |
| Teammate bot | A script that simulates a second developer, pushing commits, opening PRs and occasionally misbehaving |
| Project P03 | The course capstone: a team repository with the full protected workflow set up |

## 5. Architecture and working principles

### 5.1 Protected workflow sequence diagram

```text
Issue → branch → commit (signed) → push → PR (template, closing keyword)
  → CI → CODEOWNERS assigns reviewer → review → approve
  → merge (team method) → delete branch → auto-close issue
                     ↓
         Accidents: force-push | bad merge | broken main
                     ↓
         Recovery: reflog / other clone / revert PR
```

The same workflow applies to releases: branch (or tag from main), PR, review, merge, tag, platform release.

### 5.2 What project P03 needs from this lesson

Project P03 requires:

| Artefact | Where to find it |
|---|---|
| Protected main with CODEOWNERS | C09-L13 lab |
| PR template | C09-L13 lab |
| Conventional Commits with signed commits | Throughout C09-M5 |
| At least two merged PRs with reviews | This lab |
| Annotated release tag v1.0.0 with release notes | This lab |
| A recovered-from incident (reflog or revert) | This lab |
| A short retrospective | Written in this lab |

## 6. Real-world engineering examples

**The force-push on the release branch.** On the day of a planned release, an engineer ran `git push --force origin release/2.0` to "clean up the branch" before tagging. The two commits the team had just merged for QA sign-off were gone. The on-call engineer ran `git reflog show origin/release/2.0` on their local machine, found the old tip SHA, fetched it, and pushed it back as a new commit on the release branch. Total time lost: 22 minutes. Lesson: protected branches prevent force-push; protect release branches too.

**The bad merge that broke the build.** A PR merged a Terraform change that removed a required variable. The build broke. The engineer could not `reset --hard` on a protected branch. They ran `git revert -m 1 <merge-commit>`, pushed to a branch, opened a PR titled "revert: bad Terraform merge", got an emergency review and merged. Main was green again 18 minutes after the break. The lesson: `git revert -m 1` is the correct tool for a bad merge on a shared protected branch.

## 7. Technical demonstration

### 7.1 Run the teammate bot

```bash
# The bot is a script that uses a second account token
export BOT_TOKEN=<second-account-personal-access-token>
bash teammate-bot.sh setup     # creates the bot's fork, issues and initial commits
bash teammate-bot.sh run       # simulates the week: pushes, opens PRs, force-pushes
```

The bot's force-push appears in the GitHub branch activity view as a push event. Your local `git reflog show origin/feature/bot-feature` will show the old SHA if you fetched before the force-push.

### 7.2 Deliver your first feature

```bash
gh issue list                             # see the bot's opened issues
git switch -c feat/ISSUE-1-retry-logic
echo "retry: 3" >> config/orders-api.yml
git add . && git commit -S -m "feat(orders-api): add retry count — Fixes #1"
git push -u origin feat/ISSUE-1-retry-logic
gh pr create --title "feat(orders-api): add retry count" \
  --body "$(cat .github/PULL_REQUEST_TEMPLATE.md | sed 's/<!-- .* -->//' | head -20)"
```

### 7.3 Recover from the bot's force-push

```bash
git reflog show origin/feature/bot-feature | head -5
# find the SHA before the force-push
git fetch origin <old-sha>
git switch -c recovery/bot-feature FETCH_HEAD
git push -u origin recovery/bot-feature
gh pr create --title "recovery: restore bot feature before force-push" --base main
```

### 7.4 Revert the bad merge

```bash
BAD=$(git log --oneline --merges -1 | awk '{print $1}')
git switch -c revert/bad-merge
git revert -m 1 "$BAD" --no-edit
git push -u origin revert/bad-merge
gh pr create --title "revert: bad merge that broke main" --base main
```

## 8. Hands-on lab

The full lab is in [`../labs/LAB15_A_Week_On_The_Brewbase_Ops_Team/README.md`](../labs/LAB15_A_Week_On_The_Brewbase_Ops_Team/README.md).

- **Scenario:** a teammate-bot script simulates a week of work: competing PRs, reviews, a force-push and a bad merge. Deliver two features and a hotfix through the full workflow, recover the lost commits and revert the bad merge.
- **Environment:** saas-free; free personal account on GitHub or GitLab.com; bot uses a second free account or a token; no payment card; 70–90 minutes.
- **Validation:** the checker confirms release tags, merged PRs with reviews, restored branch and green main; learner submits a retrospective.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Bot's force-push already garbage-collected | Too long between fetch and recovery | On GitHub, check the branch activity for the old SHA; `git fetch origin <sha>` |
| `git revert -m 1` creates an empty commit | The merge commit's first parent is not main | Try `-m 2`; check `git log --parents` to identify the mainline parent |
| PR blocked: "Required status check failing" but no CI configured | Required status check set but no CI workflow exists | Remove the status check requirement or add a minimal CI workflow (C11 preview) |
| Retrospective feels formulaic | Not reflecting on what actually happened | Focus on two specific incidents from the lab: what failed, what worked, what you would do differently |

## 10. Best practices

- **Protect release branches** (not just main) before creating them.
- **Never force-push to any shared branch.** `--force-with-lease` only helps if the remote has not changed since your last fetch; if someone else has pushed, it will still reject.
- **Have a written recovery runbook.** When an incident happens, engineers under pressure make worse decisions. A runbook with the three recovery sources (local reflog, other clones, platform activity) saves time.
- **Review the retrospective with the team.** Incidents are only valuable if the lessons are recorded and shared.
- **Build P03 on this lab's repository.** The protected repository, CODEOWNERS, templates, signed commits and release tag are already in place.

## 11. Knowledge check

1. **(Multiple choice)** A teammate force-pushes to `feature/payments` and your commits are gone. The first place to look for the lost SHA is:
   *a) Your local `git reflog show origin/feature/payments` b) The server's reflog c) `git stash list` d) The `.git/ORIG_HEAD` file
   - Correct: **a**

2. **(Multiple choice)** `git revert -m 1 <merge-commit>` produces:
   a) A hard reset to the state before the merge. *b) A new commit that reverses the merge's changes, keeping the first parent (main) as the baseline. c) A rebase that removes the merge commit from history. d) A branch pointing at the pre-merge state.
   - Correct: **b**

3. **(Multiple choice)** On a protected main branch, the correct way to undo a bad merge is:
   a) `git reset --hard HEAD~1` b) `git push --force-with-lease origin main` *c) `git revert -m 1 <hash>`, push to a branch, open a PR d) Re-clone the repository.
   - Correct: **c**

4. **(Multiple choice)** A PR opened with `Fixes #42` in the body:
   a) Closes issue 42 immediately when the PR is opened. b) Links to issue 42 without closing it. *c) Closes issue 42 automatically when the PR is merged into the default branch. d) Only works on GitHub.
   - Correct: **c**

5. **(Multiple choice)** Project P03 requires, among other things:
   a) A monorepo with five services. b) Git LFS for binary assets. *c) Protected main with required reviews, CODEOWNERS, signed commits and a release tag. d) A self-hosted GitLab CE instance.
   - Correct: **c**

6. **(Scenario)** The teammate bot force-pushed to the release branch and your `origin/release/1.0@{1}` does not appear in the reflog. The platform's branch activity shows the old SHA as `abc1234`. How do you recover?
   - `git fetch origin abc1234` to fetch the object, then `git switch -c recovery/release-1.0 FETCH_HEAD` and push to the remote. Open a PR or push directly if you have branch rights.

7. **(Practical)** Write the full command to create a revert commit for a bad merge `abc1234` on a protection-compliant branch named `revert/bad-merge`.
   - `git switch -c revert/bad-merge && git revert -m 1 abc1234 --no-edit && git push -u origin revert/bad-merge`

8. **(Scenario)** After the week's lab, what three artefacts must exist in the repository to satisfy the P03 requirements listed in section 5.2?
   - Protected main with CODEOWNERS and PR template; at least two merged PRs with reviews and signed commits; annotated release tag v1.0.0 with release notes.

Answers with explanations: [`../exercises/L15_answers.md`](../exercises/L15_answers.md)

## 12. Practical assignment

**Run the week and write the retrospective.** Using the teammate-bot from the lab:

1. Deliver two features through the full protected workflow (issue → branch → signed commits → PR → review → merge → delete branch → issue closed).
2. Deliver a hotfix as a release `v1.0.1` on `release/1.0` and cherry-pick it to main via PR.
3. Recover the lost commits after the bot's force-push.
4. Revert the bot's bad merge via a PR.
5. Write a one-page `docs/retrospective.md` covering: what the workflow caught that would have been a problem without it, what the two most disruptive incidents were, and one process improvement you would recommend.

Hints: [`../exercises/L15_hints.md`](../exercises/L15_hints.md) · Solution: [`../exercises/L15_solution.md`](../exercises/L15_solution.md)

## 13. Lesson summary

- The full protected workflow is: issue → branch → signed commits → PR (template, closing keyword, CODEOWNERS reviewer) → CI → review → approve → merge → delete branch → closed issue.
- Hosted platforms do not expose the server reflog. Force-push recovery uses local reflogs, other clones and the platform's activity log.
- `git revert -m 1 <merge-commit>` is the correct tool for undoing a bad merge on a protected branch without force-pushing.
- Project P03 requires all the artefacts built in C09-M5: protected main, CODEOWNERS, templates, signed commits, release tag, and evidence of recovery from at least one incident.

## 14. Further learning

Optional. This lesson is complete without these.

- [Git Flight Rules](https://github.com/k88hudson/git-flight-rules): a recipe book for common incidents including force-push recovery.
- [GitHub Docs: about protected branches](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches): the full reference for branch protection settings.
- [DORA State of DevOps Report](https://cloud.google.com/devops/state-of-devops): delivery performance research; the retrospective connects the week's workflow to DORA metrics.
