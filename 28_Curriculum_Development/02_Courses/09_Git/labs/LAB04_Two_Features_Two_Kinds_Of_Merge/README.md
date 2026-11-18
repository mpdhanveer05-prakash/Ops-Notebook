# LAB04 — Two features, two kinds of merge

**Course:** C09 Git  
**Lesson:** C09-L04 — Branches and merging  
**Difficulty:** beginner  
**Time:** 20-30 minutes  
**Platform:** local (`ubu1` or Git Bash on host)  
**Cost:** free  

---

## Overview

You will develop three small features for the Brewbase operations toolkit on separate branches and merge them back into main using different strategies:

1. **Fast-forward merge** — a clean, linear branch with no divergence on main
2. **`--no-ff` merge** — force a merge commit to record the branch structure
3. **Three-way merge with conflict** — both branches modified the same line; you resolve it manually

After all three merges you will delete the branches and read the resulting graph.

---

## Learning outcomes

- Create, switch between, and delete branches
- Predict which merge strategy Git will use by reading the commit graph
- Resolve a merge conflict by editing conflict markers
- Read a `git log --graph` output and identify fast-forward vs. merge commits

---

## Prerequisites

- Completed C09-L02 (staging and committing)
- Git 2.28 or later

---

## Setup

```bash
cd ~/c09-labs/LAB04_Two_Features_Two_Kinds_Of_Merge
bash setup.sh
cd ~/c09-work/lab04/brewbase-week
```

---

## Task 1 — fast-forward merge

```bash
git switch -c feature/timestamp-logging
# Add a timestamped echo line to worker.sh
echo 'echo "$(date): worker started"' >> worker.sh
git add worker.sh
git commit -m "feat: add timestamp logging to worker"
git switch main
git merge feature/timestamp-logging
# Should print: "Fast-forward"
```

Confirm with `git log --oneline --graph`: no merge node, main simply advanced.

---

## Task 2 — `--no-ff` merge

```bash
# Add a config change to main first so the branch must be created after
echo "LOG_LEVEL=info" >> config/app.conf
git add config/app.conf && git commit -m "config: set log level"

git switch -c feature/retry-logic
echo "MAX_RETRIES=3" >> config/app.conf
git add config/app.conf && git commit -m "feat: add retry limit to config"

git switch main
git merge --no-ff feature/retry-logic -m "merge: add retry logic"
# If a conflict appears (both branches edited app.conf), keep both lines and
# run: git add config/app.conf && git merge --continue
```

Confirm with `git log --oneline --graph`: a merge node appears even if the branches were on a straight line.

---

## Task 3 — three-way merge with conflict

```bash
# On main: change timeout to 60
sed -i 's/timeout=10/timeout=60/' config/app.conf
git add config/app.conf && git commit -m "config: raise timeout to 60s"

# On feature: change same line to 30
git switch -c feature/health-endpoint
sed -i 's/timeout=.*/timeout=30/' config/app.conf
git add config/app.conf && git commit -m "feat: lower timeout for health checks"

git switch main
git merge feature/health-endpoint
# Git stops with a conflict in config/app.conf
```

Open `config/app.conf`, find the conflict block, and replace it with `timeout=45`. Then:

```bash
git add config/app.conf
git commit   # accept the default merge message
```

---

## Cleanup branches

```bash
git branch --merged main       # all three feature branches should appear
git branch -d feature/timestamp-logging feature/retry-logic feature/health-endpoint
git log --oneline --graph --all --decorate
```

---

## Validation

```bash
bash ~/c09-labs/LAB04_Two_Features_Two_Kinds_Of_Merge/check.sh
```

Checks:
- At least one merge commit exists in the graph
- `config/app.conf` contains no conflict markers
- `config/app.conf` contains `timeout=45`
- All three feature branches are deleted or merged

---

## Hints

`../../exercises/L04_hints.md`

## Reference solution

`../../exercises/L04_solution.md`

## Cleanup

```bash
bash cleanup.sh
```
