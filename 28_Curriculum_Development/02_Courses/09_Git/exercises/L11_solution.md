# C09-L11 Practical assignment: reference solution

## Setup

```bash
cd ~/c09-labs/LAB11_A_Bad_Day_In_The_Repository
bash setup.sh
cd ~/c09-lab11
```

## Fix 1 — discard working-tree mess

```bash
# Discard unstaged edits
git restore services/orders-api/app.js

# Ignore the stray debug.log
echo 'debug.log' >> .gitignore
git add .gitignore
git commit -m "chore: ignore debug.log"
```

**Why:** `git restore FILE` copies the indexed (staged) version back to the working tree, discarding any unstaged edits. The edits are unrecoverable after this — they were never committed.

## Fix 2 — undo the bad commit (credentials)

```bash
# Undo the last commit but keep the files unstaged
git reset --mixed HEAD~1

# Ignore the credentials file
echo 'config/db-credentials.env' >> .gitignore
git add .gitignore
git commit -m "chore: ignore db credentials file"

# Verify
git log --oneline -5
git status    # config/db-credentials.env should not appear
```

**Why:** `--mixed` moves the branch pointer back but leaves the index clear and the working tree intact. `--soft` would have re-staged everything. `--hard` would have deleted the file from disk (which you do not want — you need it locally, just not committed).

## Fix 3 — recover the hard-reset commits

```bash
# Find the SHA just before the hard reset
git reflog | head -10
# Look for the entry labelled "reset: moving to HEAD~2"
# The entry just BEFORE it (higher @{n}) is the commit to restore

# Example: if HEAD@{2} is the commit just before the reset
git reset --hard HEAD@{2}
git log --oneline -5    # two previously hidden commits reappear
```

**Why:** `git reset --hard` moves the branch pointer but does not delete the objects. The reflog retains the old pointer values for 90 days. `git reset --hard HEAD@{n}` moves the branch pointer back to that earlier position, making the commits reachable again.

## Fix 4 — revert the pushed bad commit

```bash
# Find the SHA of the experimental pricing commit
git log --oneline | grep 'experimental pricing'
# Example: abc1234 feat: experimental pricing algorithm

git revert abc1234
# Git opens an editor for the revert commit message; :wq to accept the default

git log --oneline -5    # a new revert commit appears at the top
```

**Why:** `git revert` creates a new commit that is the inverse of the target. History is not rewritten, so anyone who pulled the original commit will get the fix cleanly on next pull — no force-push, no diverging histories.

## Validation

```bash
bash ~/c09-labs/LAB11_A_Bad_Day_In_The_Repository/check.sh
```

Expected output:
```text
  PASS: working tree is clean
  PASS: config/db-credentials.env is not tracked
  PASS: debug.log is in .gitignore
  PASS: no credentials in any reachable commit
  PASS: 7+ commits reachable from HEAD (reflog rescue worked)
  PASS: a revert commit exists for the pricing algorithm change
Results: 6 passed, 0 failed
```

## Key takeaways

| Situation | Command | Reversible? |
|---|---|---|
| Discard unstaged edit | `git restore FILE` | No — lost forever |
| Unstage but keep edit | `git restore --staged FILE` | Yes — edit goes to working tree |
| Undo local commit, keep staged | `git reset --soft HEAD~1` | Yes — via reflog |
| Undo local commit, unstage | `git reset --mixed HEAD~1` | Yes — via reflog |
| Undo local commit, discard edits | `git reset --hard HEAD~1` | Yes — via reflog (90 days) |
| Undo pushed commit safely | `git revert SHA` | Yes — by reverting the revert |
| Find "lost" commits | `git reflog` | — |
