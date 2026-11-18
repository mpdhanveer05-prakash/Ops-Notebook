# LAB11 — A bad day in the repository

**Course:** C09 Git  
**Lesson:** C09-L11 — Undoing mistakes: restore, revert, reset, reflog and bisect  
**Difficulty:** intermediate  
**Time:** 30-45 minutes  
**Platform:** local (`ubu1` or Git Bash on host, Ubuntu 24.04 recommended)  
**Cost:** free  
**Broken start:** yes — `setup.sh` creates four problems for you to fix  

---

## Overview

The Brewbase repository has had a rough morning. Four things went wrong:

1. A developer left uncommitted debugging edits in `services/orders-api/app.js` and created a stray `debug.log` file.
2. Someone accidentally committed `config/db-credentials.env` (database credentials) to the branch.
3. An accidental `git reset --hard HEAD~2` wiped two commits that need to be recovered.
4. A "feat: experimental pricing algorithm" commit was pushed to `main` and introduced a pricing bug that needs to be undone without rewriting shared history.

Your job is to fix all four problems without losing any legitimate work.

---

## Learning outcomes

- Use `git restore` to discard unstaged working-tree edits
- Use `git reset --mixed HEAD~1` to undo a local commit cleanly
- Use `git reflog` and `git reset --hard HEAD@{n}` to recover commits hidden by an accidental hard reset
- Use `git revert` to safely undo a pushed commit on a shared branch

---

## Prerequisites

- Completed C09-L02 (staging and committing) and C09-L03 (objects and refs)
- Git 2.34 or later
- Basic Bash familiarity

---

## Setup

```bash
cd ~/c09-labs/LAB11_A_Bad_Day_In_The_Repository
bash setup.sh
cd ~/c09-lab11
```

After setup, `check.sh` should report failures — that is expected. Your goal is to make it pass.

```bash
bash ~/c09-labs/LAB11_A_Bad_Day_In_The_Repository/check.sh   # expect failures
```

---

## Tasks

Work through the four problems in order. Run `git status`, `git log --oneline`, and `git reflog` freely to understand the state before each fix.

### Problem 1: clean the working tree

`git status` shows modified and untracked files. Discard the working-tree edits to `services/orders-api/app.js` and ensure `debug.log` will not appear in `git status` again.

**Commands to know:** `git restore FILE`, `git restore --staged FILE`, `.gitignore`

### Problem 2: undo the bad commit

`git log --oneline` shows a commit that added `config/db-credentials.env`. Undo that commit and add the file to `.gitignore`.

**Commands to know:** `git reset --mixed HEAD~1`, `.gitignore`

### Problem 3: recover the hard-reset commits

Two feature commits are missing from `git log`. Recover them using the reflog.

**Commands to know:** `git reflog`, `git reset --hard HEAD@{n}`

### Problem 4: revert the pushed bad commit

The "experimental pricing algorithm" commit is on `main` and has been pulled by another clone. You cannot rewrite history. Add a revert commit that undoes it.

**Commands to know:** `git revert SHA`

---

## Hints

See `../../exercises/L11_hints.md` for step-by-step guidance on each problem.

---

## Validation

```bash
bash ~/c09-labs/LAB11_A_Bad_Day_In_The_Repository/check.sh
```

All six checks should pass. If any fail, re-read the hint for that problem.

---

## Reference solution

See `../../exercises/L11_solution.md` for complete commands and explanations.

---

## Cleanup

```bash
bash ~/c09-labs/LAB11_A_Bad_Day_In_The_Repository/cleanup.sh
```
