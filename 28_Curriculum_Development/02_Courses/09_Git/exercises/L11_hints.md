# C09-L11 Practical assignment: hints

The assignment is to fix the four problems in the broken Brewbase repository that `setup.sh` created. Open one hint at a time.

<details><summary>Hint 1: finding out what is wrong (Problem 1 — unstaged mess)</summary>

Before fixing anything, survey the damage:

```bash
git status          # shows modified and untracked files
git diff            # shows what changed in the working tree
git diff --staged   # shows what is already staged (there should be nothing staged at the start)
git log --oneline -5
```

The working tree has leftover edits in `services/orders-api/app.js` and an untracked debugging file `debug.log`. You want to discard the working-tree edits without touching staged or committed content:

```bash
git restore services/orders-api/app.js
```

The `debug.log` file is not tracked and not in `.gitignore`. To stop it appearing in `git status`:

```bash
echo 'debug.log' >> .gitignore
git add .gitignore
git commit -m "chore: ignore debug.log"
```
</details>

<details><summary>Hint 2: undoing the bad commit (Problem 2 — wrong file committed)</summary>

`git log --oneline` shows a recent commit with message like "wip: temp credentials". This commit added `config/db-credentials.env` to the repository. That file should never have been committed.

**Step 1:** undo the commit but keep the file in the working tree (not staged):

```bash
git reset --mixed HEAD~1
```

**Step 2:** add the file to `.gitignore` before anything else:

```bash
echo 'config/db-credentials.env' >> .gitignore
git add .gitignore
git commit -m "chore: ignore db credentials file"
```

**Step 3:** verify the bad commit is gone and the file is ignored:

```bash
git log --oneline -5
git status          # config/db-credentials.env should not appear
```

> Note: in a real incident, treat the credentials as compromised and rotate them immediately. `git reset` only removes the commit from your branch; if the repository was ever pushed, the commit may be in remotes and clones.
</details>

<details><summary>Hint 3: recovering from the hard reset (Problem 3 — reflog rescue)</summary>

`git log --oneline` is missing two commits that were present earlier. Someone ran `git reset --hard HEAD~2` by mistake.

The reflog keeps a record of every position HEAD has been in:

```bash
git reflog
```

Look for entries like `HEAD@{1}: commit: feat: add worker health endpoint` and `HEAD@{2}: commit: feat: add order retry logic`. The commit just before the hard reset is the one to restore to.

```bash
# Find the SHA just before the reset in the reflog output
git reflog | head -10
# Suppose HEAD@{1} is the commit you want to return to
git reset --hard HEAD@{1}
git log --oneline -5    # the two commits should be back
```
</details>

<details><summary>Hint 4: reverting a pushed commit (Problem 4 — safe public undo)</summary>

There is a commit on `main` with the message "feat: experimental pricing algorithm" that introduced a bug. Because `main` has been "pushed" (in this lab, another clone already pulled it), you cannot use `reset` — that would rewrite shared history.

The safe approach is `git revert`:

```bash
git log --oneline        # find the SHA of the bad commit
git revert <sha>         # creates a new commit that undoes it
git log --oneline -5     # confirm: a new revert commit appears
```

`git revert` adds a new commit that reverses the changes of the target commit. The original commit stays in history, which is exactly what you want on a shared branch.
</details>
