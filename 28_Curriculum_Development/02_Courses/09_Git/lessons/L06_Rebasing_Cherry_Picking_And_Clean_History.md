---
id: C09-L06
course: C09
module: C09-M2
title: Rebasing, cherry-picking and clean history
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C09-L05]
environment: local
cost: "Free"
tools: ["Git 2.4x", "nano or VS Code"]
diagrams: [C09-D06]
labs: [C09-LAB06]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Rebasing, cherry-picking and clean history

## 1. Lesson introduction

Merge commits preserve the full story of how work happened. Rebase rewrites that story so it looks like the work was done on top of the current state of main. Neither is universally correct — the right choice depends on what your team values in its history.

In Brewbase's review workflow, engineers are asked to tidy a feature branch before opening a pull request: squash the "WIP" commits, reword the typo-ridden commit messages, and rebase onto the latest main so reviewers see a clean linear diff. This lesson covers all of that, plus cherry-picking a specific commit onto a release branch.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Understand the commit graph (DAG, HEAD, branches as pointers) | [C09-L03](L03_Inside_Git_Objects_Refs_And_The_Commit_Graph.md) |
| Merge branches and resolve conflicts | [C09-L04](L04_Branches_And_Merging.md), [C09-L05](L05_Resolving_Merge_Conflicts.md) |

**Self-check:** After `git rebase main` on `feature`, do the commits on `feature` have the same SHA-1 hashes as before?

## 3. Learning objectives

After this lesson you will be able to:

1. **Rebase** a feature branch onto an updated main and resolve conflicts during the rebase.
2. **Squash, fixup, reword, drop and reorder** commits with interactive rebase.
3. **Use `--fixup` and `--autosquash`** to tidy history without an interactive editor.
4. **Cherry-pick** a specific commit onto another branch.
5. **Explain** the golden rule: never rewrite history others have already fetched.

## 4. Conceptual explanation

### 4.1 What rebase does

`git rebase main` on a feature branch replays every commit on the feature branch on top of the current tip of main. Each replayed commit is **new**: same diff, new parent, new SHA-1. The result looks as if the feature work was started after the latest main commit.

```text
Before:                    After git rebase main (on feature):
        C──D  (feature)              C'──D'  (feature, new commits)
       /                            /
A──B──E  (main)        A──B──E (main)
```

### 4.2 Interactive rebase

```bash
git rebase -i main    # or git rebase -i HEAD~4 to edit the last 4 commits
```

An editor opens listing the commits oldest-first. Each line starts with a command:

| Command | Effect |
|---|---|
| `pick` | Keep the commit as-is |
| `reword` | Keep the commit; edit its message |
| `edit` | Pause to amend the commit |
| `squash` | Merge into the previous commit; edit the combined message |
| `fixup` | Merge into the previous commit; discard this commit's message |
| `drop` | Delete the commit |

Reorder lines to reorder commits. Delete a line to drop it.

### 4.3 `--fixup` and `--autosquash`

Create a fixup commit that knows which commit it belongs to:

```bash
git commit --fixup HEAD~2    # marks this commit as a fixup for the commit two back
git rebase -i --autosquash main  # arranges and applies fixups automatically
```

This avoids opening the interactive editor for the arrangement step; you only review the final order.

### 4.4 Cherry-pick

```bash
git cherry-pick <hash>           # copy one commit onto the current branch
git cherry-pick A..B             # copy a range (A exclusive, B inclusive)
git cherry-pick -x <hash>        # append "(cherry picked from commit <hash>)" to message
```

Cherry-pick copies the *diff* of a commit and applies it as a new commit. The new commit has a different SHA-1 and a different parent. If the diff does not apply cleanly, Git pauses with a conflict.

### 4.5 The golden rule

**Do not rewrite commits that others have already fetched.** When you rebase, the old commits still exist in other clones. If a colleague has based work on them, their history will diverge from yours in an irreconcilable way. The rule: rewrite only commits that exist in **your local repository and nowhere else** (or on a personal fork branch nobody else has fetched).

If you must push a rewritten branch, use `git push --force-with-lease` (never plain `--force`). `--force-with-lease` refuses if the remote branch has commits you have not fetched, preventing accidental overwrites.

### Key terms

| Term | Meaning |
|---|---|
| Rebase | Replay commits on top of a different base; creates new commits with new SHAs |
| Interactive rebase | Rebase with an editor to squash, reword, drop or reorder commits |
| Squash | Combine a commit with the one above it into one commit |
| Fixup | Like squash but discards the commit's message |
| Cherry-pick | Copy a single commit's diff onto the current branch as a new commit |
| `--force-with-lease` | Push that refuses if the remote has unexpected new commits |

## 5. Architecture and working principles

### 5.1 Merge versus rebase on the same history

```mermaid
%% C09-D06 Merge vs rebase on the same history
gitGraph
   commit id: "A"
   commit id: "B"
   branch feature
   commit id: "C"
   commit id: "D"
   checkout main
   commit id: "E"
```

*Figure C09-D06: the same diverged history resolved two ways — a merge commit joins both lines; a rebase moves feature onto E, creating C' and D' with new hashes. The result is linear.*

**Merge** creates a new merge commit that has two parents. The full history of both branches is preserved. The graph is not linear.

**Rebase** replays the feature commits on top of E, producing C' and D'. The graph is linear. The original C and D are abandoned (they may eventually be garbage-collected).

Trade-off: merge preserves true history ("this feature was developed in parallel"); rebase creates readable history ("this feature was added after E"). Choose per team convention, not personal preference, and document the choice.

## 6. Real-world engineering examples

**The 23-commit pull request.** A Brewbase engineer opened a pull request with 23 commits — including "fix typo", "oops", "add missing newline at EOF" and three "WIP" commits. The reviewer asked for a tidy-up before review. The engineer ran `git rebase -i main`, squashed the fixup commits, dropped the WIP commits and reworded two messages. The result was four clean commits and a review that took 20 minutes instead of two hours.

**The release hotfix.** A bug was found in production after main had moved on with ten new features. The fix was a single commit on main. The on-call engineer ran `git cherry-pick -x <hash>` on the `release/1.2` branch to copy just the fix. The `-x` flag appended the source hash to the message, creating a permanent audit trail. The release branch was tagged and deployed without touching any of the unready features on main.

## 7. Technical demonstration

### 7.1 Rebase with a conflict

```bash
mkdir -p ~/c09-rebase && cd ~/c09-rebase && git init -b main
echo "timeout: 30" > config.yml && git add . && git commit -m "initial"
git switch -c feature/timeout
echo "timeout: 60" > config.yml && git add . && git commit -m "feat: increase timeout"
git switch main
echo "timeout: 45" > config.yml && git add . && git commit -m "fix: set timeout for staging"
git switch feature/timeout
git rebase main
```

```text
CONFLICT (content): Merge conflict in config.yml
error: could not apply abc1234... feat: increase timeout
Resolve all conflicts manually, mark them as resolved with
"git add/rm <conflicted_files>", then run "git rebase --continue".
```

```bash
echo "timeout: 60" > config.yml   # keep feature value
git add config.yml
git rebase --continue
git log --oneline --graph
```

### 7.2 Interactive rebase: squash and reword

```bash
git log --oneline -5
# abc1234 fix typo
# def5678 oops forgot file
# 789abcd feat: add retry logic
# ...
git rebase -i HEAD~3
```

In the editor, change the first two lines to `fixup` under `pick 789abcd`:

```text
pick 789abcd feat: add retry logic
fixup def5678 oops forgot file
fixup abc1234 fix typo
```

Save and close. Result: one clean commit.

### 7.3 Cherry-pick

```bash
git switch release/1.0
git cherry-pick -x abc1234   # copy the security fix from main
git log --oneline -1
# abc5678 fix: patch CVE-2026-1234 (cherry picked from commit abc1234)
```

## 8. Hands-on lab

The full lab is in [`../labs/LAB06_Tidy_A_Feature_Branch_Before_Review/README.md`](../labs/LAB06_Tidy_A_Feature_Branch_Before_Review/README.md).

- **Objective:** take a provided nine-commit feature branch, rebase onto updated main (one conflict), squash it into three clean commits, and cherry-pick one fix onto a release branch.
- **Environment:** local; free; 40–55 minutes.
- **Validation:** `bash check.sh` verifies commit count, messages, content and that the release branch has exactly the one cherry-picked fix.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `git push` rejected after rebase | Remote has the old commits; histories diverged | `git push --force-with-lease` (confirm you are on a personal branch) |
| `rebase --continue` fails with "No changes" | The commit whose diff was already in the base was a no-op after rebase | `git rebase --skip` to skip that empty commit |
| Rebase left in detached HEAD | Rebase aborted midway | `git rebase --abort` to restore the branch |
| Cherry-pick picks the wrong commit | Range `A..B` is exclusive of A | Use `A^..B` to include A, or list hashes explicitly |
| Squash lost a commit's changes | `fixup` discards the message but keeps the diff; `drop` discards both | Verify with `git show` before and after; use `squash` if you want to review the merged message |

## 10. Best practices

- **Rebase feature branches before opening a pull request**, not after reviews start, to avoid re-review overhead.
- **Never rebase a shared branch** (main, develop, release/*). Only rebase branches that exist only in your clone or on a personal fork.
- **Use `--force-with-lease` instead of `--force`** whenever a force-push is necessary.
- **Use `--fixup` commits during development** to mark corrections, then `--autosquash` at review time.
- **Cherry-pick with `-x`** so the source commit is recorded in the message.
- **Keep rebases short.** A rebase over 100 commits is a risk; consider a merge with a squash instead.

## 11. Knowledge check

1. **(Multiple choice)** After `git rebase main` on `feature`, the commits on `feature`:
   a) Have the same SHAs as before. *b) Have new SHAs because they have new parent commits. c) Are deleted from the repository. d) Are moved to main.
   - Correct: **b**

2. **(Multiple choice)** In an interactive rebase, `fixup` differs from `squash` because:
   a) `fixup` keeps the commit as-is. *b) `fixup` discards the commit's message; `squash` lets you edit the combined message. c) `fixup` deletes the commit entirely. d) `fixup` runs only on merge commits.
   - Correct: **b**

3. **(Multiple choice)** `git push --force-with-lease` differs from `git push --force` because:
   a) It is slower. *b) It refuses if the remote branch has commits the pusher has not fetched. c) It always succeeds. d) It rewrites the remote's reflog.
   - Correct: **b**

4. **(Multiple choice)** `git cherry-pick -x abc1234` differs from `git cherry-pick abc1234` because:
   a) It includes all parent commits. b) It cherry-picks a range. *c) It appends the source commit hash to the commit message. d) It skips conflicts.
   - Correct: **c**

5. **(Multiple choice)** A `rebase --continue` immediately produces "nothing to commit". This usually means:
   a) The rebase is complete. *b) The commit being replayed introduced no new changes (it was already in the base). c) There are unresolved conflicts. d) The branch pointer did not move.
   - Correct: **b**

6. **(Scenario)** A colleague fetched your feature branch and based two commits on it. You then rebased your feature branch and force-pushed. What problem does this create?
   - Your colleague's commits still reference the old (now abandoned) commits as their parent. Their history has diverged from yours; they cannot merge or rebase cleanly without confusion.

7. **(Practical)** Write the commands to create a fixup commit for `HEAD~1` and then apply it automatically.
   - `git commit --fixup HEAD~1` then `git rebase -i --autosquash HEAD~3` (or appropriate base).

8. **(Scenario)** You have a security fix on `main` at hash `abc1234` and need it on `release/2.0`. Write the cherry-pick command that also records the source hash in the message.
   - `git switch release/2.0 && git cherry-pick -x abc1234`

Answers with explanations: [`../exercises/L06_answers.md`](../exercises/L06_answers.md)

## 12. Practical assignment

**Tidy the Brewbase ops feature branch.** You have a feature branch with eight commits. Three are "WIP", one is a typo fix for the commit before it, and one is in the wrong order. Additionally, main has moved on with two new commits that conflict with one of your commits.

1. Rebase `feature/ops-cleanup` onto the latest `main`, resolving any conflict.
2. Use interactive rebase to squash the typo fix, drop the WIP commits, and reorder two commits so the config change comes before the script change.
3. The final branch should have exactly three commits with messages following Conventional Commits format.
4. Cherry-pick the rollback script commit onto `release/2.1` with `-x`.

Hints: [`../exercises/L06_hints.md`](../exercises/L06_hints.md) · Solution: [`../exercises/L06_solution.md`](../exercises/L06_solution.md)

## 13. Lesson summary

- **Rebase** replays commits on a new base, creating new commits with new SHAs. The result looks like the work was done last, in linear order.
- **Interactive rebase** (`-i`) lets you squash, fixup, reword, drop and reorder commits before sharing them.
- **`--fixup` + `--autosquash`** automate the arrangement of fixup commits.
- **Cherry-pick** copies one commit's diff onto the current branch as a new commit; use `-x` to record the source.
- **The golden rule:** never rewrite commits others have already fetched. Use `--force-with-lease`, not `--force`, when a force-push is unavoidable.

## 14. Further learning

Optional. This lesson is complete without these.

- [Pro Git chapter 3.6](https://git-scm.com/book/en/v2/Git-Branching-Rebasing): detailed treatment of rebase including "The Perils of Rebasing".
- [Git Flight Rules](https://github.com/k88hudson/git-flight-rules): recipe book for "I need to X" situations including complex rebases.
- [Atlassian: merging vs rebasing](https://www.atlassian.com/git/tutorials/merging-vs-rebasing): comparison with historical context.
