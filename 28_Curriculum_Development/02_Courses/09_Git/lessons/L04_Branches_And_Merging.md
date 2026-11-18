---
id: C09-L04
title: "Branches and merging"
course: C09
module: C09-M2
type: hands-on
level: beginner
duration: 105
lab_id: C09-LAB04
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# L04 - Branches and Merging

---

## 1. Lesson introduction

Every production system eventually needs two streams of work running simultaneously: someone must fix a critical bug in what is already live while the team continues building the next feature. Git branches make this possible. A branch is nothing more than a named pointer to a commit, but that simplicity is exactly what makes branches cheap, fast, and central to every professional workflow.

This lesson takes you from first principles through to the two fundamental merge strategies Git uses: the elegant fast-forward and the deliberate three-way merge. You will also meet `git stash`, the tool that saves half-finished work so you can switch contexts safely. By the end you will be able to look at any commit graph and immediately predict what kind of merge a given pair of branches will produce.

---

## 2. Prerequisites

Before starting this lesson you should be able to:

- Stage and commit files and read `git log --oneline` output (covered in L02)
- Explain what HEAD is and how the working tree, index, and repository relate to each other (covered in L02)
- Navigate a terminal and run basic shell commands

No prior experience with branches is assumed.

---

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create, switch, list, rename, and delete branches using `git branch`, `git switch`, and their flags
2. Explain fast-forward and three-way merges and predict which one a merge will produce by inspecting the commit graph
3. Merge branches with and without `--no-ff` and read the result in a `--graph` log
4. Identify merged and unmerged branches and clean up safely using `--merged` and `--no-merged`

---

## 4. Conceptual explanation

### What a branch actually is

Open any Git repository and look inside `.git/refs/heads/`. Each file in that directory is a branch. The file contains exactly one thing: the SHA-1 hash of a commit. That is all a branch is - a 41-byte file. When you make a new commit, Git writes the new commit's hash into that file, moving the branch pointer forward.

Compare that to a traditional version-control system where "branching" might copy the entire codebase into a new directory. Git's approach costs almost nothing, which is why Git workflows encourage branching early and often.

### The HEAD pointer

HEAD is a special reference that answers the question "which commit am I currently working from?" In normal operation HEAD points to a branch name (not directly to a commit). When you commit, the branch moves forward, and HEAD follows because HEAD points to the branch. This is what "being on a branch" means.

### Fast-forward merge

Suppose your repository looks like this:

```
A --- B --- C    (main)
             \
              D --- E    (feature)
```

`main` is at commit C. `feature` is at commit E. The commits D and E are direct descendants of C - there is a straight line from C to E with no detours. If you merge `feature` into `main`, Git does not need to create a new merge commit. It simply moves the `main` pointer from C to E. This is called a **fast-forward merge** because the branch pointer just moves forward along existing commits.

The result:

```
A --- B --- C --- D --- E    (main, feature)
```

The key condition: a fast-forward is only possible when the target branch (main) has not received any new commits since the source branch (feature) was created.

### Three-way merge

Now suppose after creating `feature`, someone commits directly to `main`:

```
A --- B --- C --- F    (main)
             \
              D --- E    (feature)
```

`main` is now at F. `feature` is at E. There is no longer a straight-line path from F to E. Git cannot fast-forward. Instead it performs a **three-way merge**, using three commits:
- The **merge base**: the most recent common ancestor of both branch tips (commit C in this case)
- The tip of the target branch (F)
- The tip of the source branch (E)

Git computes what changed between C and F (on main) and what changed between C and E (on feature), then combines those changes. The result is a new **merge commit** M that has two parents: F and E.

```
A --- B --- C --- F --- M    (main)
             \         /
              D --- E       (feature)
```

### Finding the merge base

You can ask Git to show you what the merge base would be before merging:

```bash
git merge-base main feature
```

This prints the SHA of commit C. Understanding the merge base helps you reason about what changes will be combined during a merge and whether a conflict is likely.

### Forcing a merge commit with --no-ff

Sometimes you want to preserve the fact that a group of commits came from a feature branch, even when a fast-forward would be possible. The `--no-ff` flag tells Git to always create a merge commit:

```bash
git merge --no-ff feature/add-endpoint
```

This produces a merge commit M even when main and feature are on a straight line, keeping the branch structure visible in the graph.

### Stash: a temporary safe place

Mid-task interruptions are a fact of engineering life. You are halfway through implementing a feature when a colleague asks you to review something on a different branch. Your working tree has changes you are not ready to commit. `git stash` saves those changes away on a temporary stack so your working tree becomes clean:

```bash
git stash push -m "wip: timeout setting"   # save with a description
git switch other-branch                    # switch freely
# ... do your review ...
git switch feature/my-work
git stash pop                              # restore your changes
```

The stash is local and not sent to remotes. It is a convenience, not a collaboration tool.

### Key terms

| Term | Definition |
|------|-----------|
| **Branch pointer** | A named reference (a file in `.git/refs/heads/`) storing the SHA of the branch's tip commit |
| **Fast-forward merge** | A merge where the target branch pointer simply advances along existing commits because no divergence occurred |
| **Three-way merge** | A merge that combines changes from two diverged branch tips using their common ancestor as a base, producing a new merge commit |
| **Merge base** | The most recent common ancestor commit of two branches; the starting point Git uses for a three-way merge |
| **Merge commit** | A commit with two parents produced by a three-way merge (or a forced --no-ff merge) |
| **Stash** | A stack of WIP snapshots saved with `git stash push` and restored with `git stash pop` |

---

## 5. Architecture and working principles

The diagram below shows both merge strategies side by side. On the left, feature branched from main and main received no new commits - a fast-forward is possible. On the right, both branches advanced from the same ancestor - a three-way merge is required.

```mermaid
%% C09-D05 Fast-forward vs three-way merge
%% Used in: C09-L04. Alt text: Two side-by-side commit graphs. Left shows a fast-forward merge: main was behind feature by two commits; after the merge, main simply moves forward to match feature with no new commit. Right shows a three-way merge: main and feature both advanced from a common ancestor; a new merge commit M is created with two parents, one from each branch.

flowchart LR
    subgraph FF["Fast-forward merge"]
        direction LR
        A1((A)) --> B1((B)) --> C1((C))
        C1 --> D1((D)) --> E1((E))
        MAIN1["main (before)"] -.-> C1
        FEAT1["feature"] -.-> E1
        MAIN1AFTER["main (after)"] -.-> E1
    end

    subgraph TW["Three-way merge"]
        direction LR
        A2((A)) --> B2((B)) --> C2((C))
        C2 --> F2((F))
        C2 --> D2((D)) --> E2((E))
        F2 --> M2((M))
        E2 --> M2
        MAIN2["main"] -.-> F2
        FEAT2["feature"] -.-> E2
        MAIN2AFTER["main (after)"] -.-> M2
        BASE["merge-base"] -.-> C2
    end
```

**How Git performs a three-way merge internally:**

1. Git locates the merge base (the most recent common ancestor) using a depth-first search of the commit graph.
2. It diffs the merge base against the left branch tip (target, e.g. main at F) to build a "left change set."
3. It diffs the merge base against the right branch tip (source, e.g. feature at E) to build a "right change set."
4. It applies both change sets to the merge base snapshot. Where the same lines were changed by both sides, Git cannot decide automatically - that is a conflict requiring manual resolution.
5. Git writes a new commit object with two parent SHAs and sets the branch pointer to that new commit.

**Where branch pointers live on disk:**

```
.git/
  HEAD              -> ref: refs/heads/main
  refs/
    heads/
      main          -> a1b2c3d4... (SHA of tip)
      feature/add-endpoint -> e5f6a7b8... (SHA of tip)
```

A branch creation (`git branch new-branch`) simply writes a new 41-byte file. A commit on that branch updates one file. Deletion removes the file. This architecture makes branching an O(1) operation regardless of repository size.

---

## 6. Real-world engineering examples

**Feature branches in Brewbase development**

The Brewbase team maintains strict rules: `main` is always deployable. Every change - no matter how small - starts on a feature branch. The orders-api team uses naming like `feature/order-pagination`, `fix/timeout-handling`, `chore/dependency-update`. Each branch starts from a fresh `git switch -c` from an up-to-date main.

When a feature is complete and reviewed, the team merges with `--no-ff` even if fast-forward is possible, because the merge commit provides an audit trail: "this group of commits arrived as a unit via PR #47." The CI system then runs against the merge commit, not just the branch tip.

**Emergency hotfixes**

The on-call engineer discovers that the Python worker crashes when RabbitMQ sends a malformed message. Main is mid-sprint with partially integrated inventory-api changes. The engineer runs:

```bash
git stash push -m "wip: inventory rate-limit feature"
git switch -c hotfix/worker-message-validation
# ... fix and test ...
git switch main
git merge --no-ff hotfix/worker-message-validation
git stash pop
```

The stash ensures the half-built feature is not accidentally included in the hotfix commit.

**Visualising the graph at Brewbase**

The Brewbase team has a shell alias `git lg` mapped to:

```bash
git log --oneline --graph --decorate --all
```

This one command gives a complete picture of where every branch is relative to every other branch, which is invaluable when deciding whether a merge will fast-forward or require three-way resolution.

**Branch lifecycle conventions**

After merging, the Brewbase team deletes branches promptly using `git branch -d`. The `-d` flag (lowercase) is "safe delete" - it refuses to delete a branch that has unmerged commits. The capital `-D` forces deletion regardless. Teams audit unmerged work monthly with:

```bash
git branch --no-merged main
```

Any branch older than two weeks that is not merged triggers a conversation about whether the work is still needed.

---

## 7. Technical demonstration

The following session shows all branch and merge operations step by step. Work is done in a scratch copy of the brewbase-ops repository.

### Setup

```bash
mkdir -p /tmp/brewbase-demo && cd /tmp/brewbase-demo
git init
git config user.email "demo@brewbase.local"
git config user.name "Demo User"

echo "#!/bin/bash" > check-orders.sh
echo "echo 'checking orders'" >> check-orders.sh
git add check-orders.sh
git commit -m "Initial: add check-orders script"

echo "echo 'v2: added validation'" >> check-orders.sh
git add check-orders.sh
git commit -m "Add input validation to check-orders"
```

### Part 1: Fast-forward merge

```bash
# Create and switch to a feature branch
git branch feature/add-endpoint
git switch feature/add-endpoint
# (or in one step: git switch -c feature/add-endpoint)

# Two commits on the feature branch
echo "echo 'endpoint: /orders'" >> check-orders.sh
git add check-orders.sh
git commit -m "feat: add /orders endpoint stub"

echo "echo 'endpoint: /orders ready'" >> check-orders.sh
git add check-orders.sh
git commit -m "feat: implement /orders endpoint"

# View the graph - main is two commits behind
git log --oneline --graph --decorate --all
# * abc1234 (HEAD -> feature/add-endpoint) feat: implement /orders endpoint
# * def5678 feat: add /orders endpoint stub
# * 9abc012 (main) Add input validation to check-orders
# * 3def456 Initial: add check-orders script

# Switch back to main - note it has NOT moved
git switch main
git log --oneline --graph --decorate --all

# Merge: main is a direct ancestor of feature, so this will fast-forward
git merge feature/add-endpoint
# Output: Updating 9abc012..abc1234
# Fast-forward
#  check-orders.sh | 2 ++
#  1 file changed, 2 insertions(+)

# Graph after: main and feature/add-endpoint point to the same commit
git log --oneline --graph --decorate --all
# * abc1234 (HEAD -> main, feature/add-endpoint) feat: implement /orders endpoint
# * def5678 feat: add /orders endpoint stub
# * 9abc012 Add input validation to check-orders
# * 3def456 Initial: add check-orders script
```

### Part 2: Forcing a merge commit with --no-ff

```bash
# Create another branch from current main
git switch -c feature/health-check

echo "echo 'health: ok'" >> check-orders.sh
git add check-orders.sh
git commit -m "feat: add health check output"

git switch main

# Fast-forward WOULD be possible, but we force a merge commit
git merge --no-ff feature/health-check -m "Merge feature/health-check: add health endpoint"

# Graph now shows a merge commit with two parents
git log --oneline --graph --decorate --all
# *   f1a2b3c (HEAD -> main) Merge feature/health-check: add health endpoint
# |\
# | * d4e5f6a (feature/health-check) feat: add health check output
# |/
# * abc1234 (feature/add-endpoint) feat: implement /orders endpoint
# * def5678 feat: add /orders endpoint stub
# * 9abc012 Add input validation to check-orders
```

### Part 3: Three-way merge

```bash
# Start a new branch from current main
git switch -c feature/retry-logic

echo "echo 'retry: enabled'" >> check-orders.sh
git add check-orders.sh
git commit -m "feat: add retry logic"

# IMPORTANT: also commit something to main before merging
git switch main
echo "echo 'timeout: 30s'" >> check-orders.sh
git add check-orders.sh
git commit -m "config: set default timeout"

# Now both branches have diverged from their common ancestor
git log --oneline --graph --decorate --all
# * c3d4e5f (HEAD -> main) config: set default timeout
# | * a1b2c3d (feature/retry-logic) feat: add retry logic
# |/
# *   f1a2b3c Merge feature/health-check ...

# Find the merge base explicitly
git merge-base main feature/retry-logic
# Output: f1a2b3c... (the merge commit)

# Merge - this MUST be a three-way merge
git merge feature/retry-logic -m "Merge feature/retry-logic: add retry logic"

git log --oneline --graph --decorate --all
# *   8e9f0a1 (HEAD -> main) Merge feature/retry-logic: add retry logic
# |\
# | * a1b2c3d (feature/retry-logic) feat: add retry logic
# * | c3d4e5f config: set default timeout
# |/
# *   f1a2b3c Merge feature/health-check ...
```

### Part 4: Stash

```bash
# Start editing a file but get interrupted
echo "TIMEOUT=60" >> check-orders.sh

# Working tree is dirty - you cannot switch without committing or stashing
git status
# modified: check-orders.sh

# Save work to stash with a message
git stash push -m "wip: timeout setting"

# Working tree is now clean
git status
# nothing to commit, working tree clean

# Switch freely
git switch feature/retry-logic
# ... do some work ...
git switch main

# See what's in the stash
git stash list
# stash@{0}: On main: wip: timeout setting

# Restore the saved work
git stash pop
# Applied: stash@{0}: On main: wip: timeout setting
```

### Part 5: Branch management

```bash
# List merged branches (safe to delete)
git branch --merged main
# * main
#   feature/add-endpoint
#   feature/health-check
#   feature/retry-logic

# List unmerged branches (not safe to delete with -d)
git branch --no-merged main
# (empty - all branches are merged)

# Safe delete merged branches
git branch -d feature/add-endpoint
git branch -d feature/health-check
git branch -d feature/retry-logic

# Rename a branch
git branch -m feature/old-name feature/new-name
```

---

## 8. Hands-on lab

**Lab:** C09-LAB04 - Two Features, Two Kinds of Merge

See `labs/LAB04_Two_Features_Two_Kinds_Of_Merge/README.md` for full instructions.

**What you will do:**

You have been given a repository with `main` and two feature branches already in place:

- `feature/timestamp` - one commit ahead of main, no commits on main since branching
- `feature/retry` - branched from main's first commit, with main having since advanced

**Your tasks:**

1. Use `git stash` to save the half-modified file, then merge `feature/timestamp` into `main` (it should fast-forward)
2. Merge `feature/retry` into `main` (this requires a three-way merge)
3. Verify both branches appear in `git branch --merged`
4. Delete both merged feature branches
5. Restore your stashed work

Run `bash check.sh` when done to verify all acceptance criteria.

---

## 9. Common mistakes and troubleshooting

**"I expected a fast-forward but got a merge commit"**

You (or a CI system, or another team member) committed to main after you branched. Run:

```bash
git log --oneline --graph --decorate --all
```

Look for any commits on `main` that are not ancestors of your feature branch. If those commits appeared by mistake (e.g. a direct commit to main that should have been on a branch), consider rebasing your feature branch before merging. If they are legitimate, accept the three-way merge.

**"fatal: refusing to merge unrelated histories"**

This happens when you try to merge two branches that have no common ancestor at all. The most common cause is `git init` on two separate directories and then trying to merge them. If this is intentional (e.g. combining two separate projects), use `--allow-unrelated-histories`, but verify this is really what you want.

**"I deleted a branch with -D and now I can't find those commits"**

Deleting a branch only removes the pointer file, not the commits. The commits are still in the repository and accessible via `git reflog`. Find the commit hash in the reflog and either `git checkout <hash>` to inspect it or `git branch recovery-branch <hash>` to recreate the branch.

**"git stash pop brought back conflicts"**

If the stash was created on a different branch or the file has changed since you stashed, the pop may conflict. Git treats this like a merge conflict. Resolve the markers, stage the files, and then manually drop the stash entry with `git stash drop`.

**"I can't delete a branch - 'not fully merged'"**

The branch has commits that are not reachable from `main` (or the branch you specified). Either merge the branch first, or use `git branch --no-merged` to review what would be lost, and only use `-D` if you are certain you want to discard those commits.

**"The graph looks wrong - merge commit is in the wrong place"**

After `git merge`, the merge commit belongs to the branch you were ON when you ran the command (the target branch). If you ran `git merge main` while on a feature branch, the merge commit is on the feature branch, not on main. Always check: which branch am I on (`git branch` or the prompt), and which direction does the arrow go?

---

## 10. Best practices

**Branch naming conventions**

Use slash-prefixed names to group related branches: `feature/`, `fix/`, `chore/`, `release/`. Many tools (GitHub, GitLab, CI systems) treat the prefix as a category. Keep names short, lowercase, and hyphenated: `feature/order-pagination` not `Feature_Order_Pagination_v2_FINAL`.

**Keep branches short-lived**

Long-lived branches accumulate divergence from main, increasing the probability and severity of conflicts. Merge frequently or at minimum rebase your branch against main regularly. Many teams enforce a maximum branch age (e.g. two weeks) in their workflow guidelines.

**Use --no-ff for feature merges, allow fast-forward for hotfixes**

A merge commit for a feature provides valuable history: it groups related commits, links back to the PR, and makes `git log` tell a coherent story. For a hotfix with a single commit, a fast-forward is cleaner because there is nothing to group.

**Always verify before deleting**

Run `git branch --merged main` before any branch cleanup. Never use `-D` without first checking `git log` on the branch to understand what commits exist there.

**Name your stashes**

`git stash push -m "wip: timeout setting"` is far more useful than the default message. When you have multiple stash entries, meaningful names prevent accidentally popping the wrong one.

**Check the graph before merging**

A quick `git log --oneline --graph --decorate --all` before running `git merge` takes five seconds and tells you exactly what kind of merge will happen, whether a conflict is likely, and whether the branch is already up to date.

---

## 11. Knowledge check

**Question 1**

You are on `main` at commit C. You create `feature` and make two commits D and E. You switch back to main and run `git merge feature`. What type of merge occurs and why?

A) Three-way merge, because there are two different branches  
B) Fast-forward merge, because main has no new commits since feature branched  
C) Fast-forward merge, because feature has exactly two commits  
D) Three-way merge, because E is two commits ahead of C  

**Correct answer: B** - Fast-forward is possible because main has not advanced since the branch point. The number of commits on the feature branch is irrelevant.

---

**Question 2**

What is the merge base of two branches?

A) The first commit in the repository  
B) The most recent common ancestor commit of both branch tips  
C) The commit at which the branches were created  
D) The commit that will be created when the branches merge  

**Correct answer: B** - The merge base is the most recent common ancestor, found by traversing both branches' histories backward until they meet.

---

**Question 3**

You run `git merge --no-ff feature/x`. Main and feature/x are on a straight line (fast-forward would be possible). What happens?

A) Git refuses and prints an error  
B) Git fast-forwards anyway, ignoring --no-ff  
C) Git creates a merge commit with two parents  
D) Git creates a merge commit with one parent  

**Correct answer: C** - `--no-ff` forces a merge commit regardless of whether fast-forward is possible. The merge commit will have two parents: the previous main tip and the feature tip.

---

**Question 4**

Which command saves your current working tree changes to the stash with the label "wip: auth fix"?

A) `git stash save "wip: auth fix"`  
B) `git stash push -m "wip: auth fix"`  
C) `git stash -m "wip: auth fix"`  
D) Both A and B work, but B is preferred  

**Correct answer: D** - `git stash save` is the older form; `git stash push -m` is the modern equivalent. Both work, but `push` is recommended.

---

**Question 5**

You want to delete a branch that has already been merged into main. Which command is safest?

A) `git branch -D feature/done`  
B) `git branch -d feature/done`  
C) `git branch --delete feature/done`  
D) Both B and C (they are identical)  

**Correct answer: D** - `-d` and `--delete` are synonyms. Both refuse to delete a branch with unmerged commits. `-D` is the forced variant that bypasses this check.

---

**Question 6**

You run `git log --oneline --graph --all` and see:

```
* a1b2c3d (HEAD -> main) config: set timeout
| * d4e5f6a (feature/retry) feat: retry on failure
|/
* 9f8e7d6 Initial commit
```

What type of merge will `git merge feature/retry` produce?

A) Fast-forward merge  
B) Three-way merge  
C) Cannot be determined from this output  
D) Octopus merge  

**Correct answer: B** - The graph clearly shows divergence: main has a commit (a1b2c3d) that is not on feature/retry, and feature/retry has a commit (d4e5f6a) not on main. They share ancestor 9f8e7d6. This requires a three-way merge.

---

**Question 7**

After popping from the stash, what does `git stash list` show about the entry you just popped?

A) It is marked as "applied" but still listed  
B) It is removed from the list  
C) It is moved to a "used" section  
D) It depends on whether conflicts occurred during the pop  

**Correct answer: B** - `git stash pop` applies the stash entry and removes it from the stash stack. If you want to keep the entry, use `git stash apply` instead.

---

**Question 8**

The command `git branch --no-merged main` lists three branches. What does this mean?

A) Those branches have never been created from main  
B) Those branches contain commits that cannot be reached from main  
C) Those branches are behind main and need to be updated  
D) Those branches have merge conflicts with main  

**Correct answer: B** - `--no-merged` lists branches whose tip commits are not reachable by traversing main's ancestry. This means they contain at least one commit not yet incorporated into main.

---

## 12. Practical assignment

### "Simulate a week of Brewbase development"

**Setup**

```bash
mkdir -p /tmp/brewbase-week && cd /tmp/brewbase-week
git init
git config user.email "you@brewbase.local"
git config user.name "You"

mkdir config
echo "timeout=10" > config/app.conf
echo '{"name": "brewbase-ops", "version": "1.0.0"}' > package.json
git add .
git commit -m "Initial: base configuration"

echo "echo 'worker starting'" > worker.sh
git add worker.sh
git commit -m "Add worker startup script"
```

**Your tasks**

1. Create branch `feature/timestamp-logging` from main. Add a line `echo "$(date): worker started"` to `worker.sh`, commit it, then switch back to main and merge it. It should fast-forward.

2. Create branch `feature/retry-logic` from main. Add `MAX_RETRIES=3` to `config/app.conf`, commit it. Then (while still on the branch) switch back to main and add `LOG_LEVEL=info` to `config/app.conf` and commit it. Now merge `feature/retry-logic` with `--no-ff` even though (after adding the conflict) a three-way merge will be required. If a conflict occurs, resolve it by keeping both lines.

3. Create branch `feature/health-endpoint` from main. Change `timeout=10` to `timeout=30` in `config/app.conf`, commit it. Switch back to main and also change `timeout=10` to `timeout=60` in the same file, commit it. Merge `feature/health-endpoint` - this will conflict on the timeout line. Resolve by choosing `timeout=45` as a compromise value.

**Acceptance criteria**

- `git branch --merged main` lists all three feature branches
- The graph (`git log --oneline --graph --all`) shows at least two merge commits
- `feature/retry-logic` merge used `--no-ff` (verify with the graph: there is a merge commit even though it was not strictly required)
- `config/app.conf` contains no conflict markers (no `<<<<<<<` or `>>>>>>>`)
- All three branches are deleted after verification

**What to submit**

A copy-paste of your `git log --oneline --graph --decorate --all` output after completing all tasks, with brief annotations explaining which merge was fast-forward, which was --no-ff, and which was three-way with conflict.

---

## 13. Lesson summary

A Git branch is a named pointer - a file containing a commit hash. Creating a branch is an O(1) operation. When you commit on a branch, the pointer advances.

**Fast-forward merge**: the target branch has not diverged from the source; Git simply moves the pointer forward with no new commit.

**Three-way merge**: both branches have diverged from a common ancestor (the merge base); Git combines both change sets and creates a new merge commit with two parents.

**`--no-ff`**: forces a merge commit even when fast-forward is possible, preserving the branch structure in the graph.

**Stash**: a temporary save point for WIP changes that lets you switch branches cleanly without committing incomplete work.

**Branch hygiene**: use `git branch --merged` and `git branch --no-merged` to audit branch state; delete merged branches promptly with `git branch -d`.

Seeing these concepts in a `git log --graph` output is a core professional skill. With practice, reading a Git graph becomes as natural as reading a table of contents.

---

## 14. Further learning

- **Git documentation**: `git help merge`, `git help branch`, `git help stash` - the official manpages are thorough and readable
- **Pro Git book** (free at git-scm.com): Chapter 3 "Git Branching" covers all topics in this lesson at greater depth
- **Atlassian Git tutorials** (atlassian.com/git): "Using Branches" and "Git Merge" provide excellent visual explanations
- **Next in this course**: L05 covers what happens when a three-way merge encounters conflicting changes - the resolution workflow, tools, and strategies for making conflicts less painful
- **Related topic**: L06 covers rebasing, an alternative to merging that rewrites branch history to maintain a linear graph - understanding this lesson is a prerequisite
- **`git rerere`**: if you find yourself resolving the same conflict repeatedly, investigate rerere (reuse recorded resolution) which memorises conflict resolutions and replays them automatically
