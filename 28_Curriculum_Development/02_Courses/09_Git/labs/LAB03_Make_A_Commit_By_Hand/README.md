# LAB03 — Make a commit by hand

**Course:** C09 Git  
**Lesson:** C09-L03 — Inside Git - objects, refs and the commit graph  
**Difficulty:** intermediate  
**Time:** 30-45 minutes  
**Platform:** local (`ubu1` or Git Bash on host)  
**Cost:** free  

---

## Overview

You will build a two-commit repository using only Git **plumbing** commands, with no `git add` or `git commit`. Then you will explore the five-commit repository that `setup.sh` created, answer questions about blob SHAs and tree contents, and practise safe detached-HEAD recovery.

By the end of this lab you will have traced every step that `git add` and `git commit` perform internally.

---

## Learning outcomes

- Create blob, tree, and commit objects with `hash-object`, `write-tree`, and `commit-tree`
- Move a branch pointer with `update-ref`
- Inspect any Git object with `git cat-file` and `git ls-tree`
- Navigate the commit graph using `HEAD~n` and `HEAD^{tree}` syntax
- Create a detached-HEAD commit and recover it onto a named branch

---

## Prerequisites

- Completed C09-L02 (staging, committing, the three-area model)
- Git 2.28 or later installed
- Basic Bash familiarity (`mkdir`, `cd`, pipes, variable assignment)

---

## Part A — Build two commits with plumbing

### Step 1: initialise a fresh repository

```bash
mkdir ~/c09-work/lab03/plumbing && cd ~/c09-work/lab03/plumbing
git init
```

### Step 2: create a blob

```bash
BLOB=$(printf 'orders: healthy\n' | git hash-object --stdin -w)
echo "Blob SHA: $BLOB"
git cat-file -t "$BLOB"   # should print: blob
git cat-file -p "$BLOB"   # should print: orders: healthy
```

### Step 3: stage the blob and write a tree

```bash
git update-index --add --cacheinfo 100644,"$BLOB",status.txt
TREE1=$(git write-tree)
echo "Tree 1 SHA: $TREE1"
git ls-tree "$TREE1"
```

### Step 4: create the first commit

```bash
C1=$(echo "chore: initial status" | git commit-tree "$TREE1")
echo "Commit 1 SHA: $C1"
git cat-file -p "$C1"
```

### Step 5: create a second blob and tree

```bash
BLOB2=$(printf 'orders: healthy\nworker: running\n' | git hash-object --stdin -w)
git update-index --add --cacheinfo 100644,"$BLOB2",status.txt
TREE2=$(git write-tree)
C2=$(echo "feat: add worker status" | git commit-tree "$TREE2" -p "$C1")
echo "Commit 2 SHA: $C2"
```

### Step 6: point main at the second commit

```bash
git update-ref refs/heads/main "$C2"
git log --oneline
git show --stat HEAD
```

**Checkpoint:** `git log` shows two commits. `git show --stat HEAD` shows one file added.

---

## Part B — Reverse-engineer the five-commit repository

```bash
cd ~/c09-labs/LAB03_Make_A_Commit_By_Hand
bash setup.sh           # creates ~/c09-work/lab03/five-commits/
cd ~/c09-work/lab03/five-commits
```

Using only read-only commands (`git log`, `git cat-file`, `git ls-tree`, `git rev-parse`), record the following in `~/c09-work/lab03/answers.txt`:

```text
Q1=<blob SHA of README.md in the third-oldest commit>
Q2=<number of unique blob SHAs for README.md across all five commits>
Q3=<full SHA-1 of the tree at HEAD>
Q4=<number of entries in the root tree at HEAD>
Q5=<SHA-1 of the second commit's parent>
```

See `../../exercises/L03_hints.md` for step-by-step help, or `../../exercises/L03_solution.md` for the reference commands.

---

## Part C — Detached HEAD and recovery

In the five-commits repository:

```bash
git switch --detach HEAD~1    # detach at the fourth commit
cat .git/HEAD                  # confirm: a raw SHA, not "ref: ..."
echo "extra line" >> README.md
git add README.md && git commit -m "test: detached experiment"
# A commit was created but no branch advanced.
git switch -c recovery         # name the tip commit
git log --oneline recovery     # confirm: recovery branch has 5 commits + the new one
```

**Confirm:** `git log --oneline recovery` shows 6 commits. The detached commit is now safely on `recovery`.

---

## Validation

```bash
cd ~/c09-labs/LAB03_Make_A_Commit_By_Hand
bash check.sh
```

`check.sh` verifies:
1. The plumbing repository (`~/c09-work/lab03/plumbing`) has exactly two commits reachable from `main`
2. Both commits were created without `git commit` (checked via author timestamp heuristic)
3. `~/c09-work/lab03/answers.txt` exists with all five `Q=value` lines
4. Q2 equals `3` and Q4 equals `3`
5. Q1, Q3, and Q5 match the expected SHAs in the five-commits repository

---

## Cleanup

```bash
bash cleanup.sh
```

Removes `~/c09-work/lab03/`.
