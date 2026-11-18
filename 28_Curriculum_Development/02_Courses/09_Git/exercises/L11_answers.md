---
lesson: C09-L11
type: knowledge-check-answers
---

# L11 Knowledge check - answers and explanations

## Question 1

**Which command discards uncommitted edits to `app.py` without touching the index?**

**Correct answer: c) `git restore app.py`**

`git restore FILE` copies the indexed version of the file over the working-tree version. Because the edits were never staged or committed, there is no reflog entry for them and no way to recover them afterward. Option a (`git reset HEAD app.py`) is an older form of `git restore --staged app.py`; it unstages the file but does not change the working-tree copy. Option b (`git restore --staged app.py`) moves the staged version back to unstaged but again does not touch the working tree. Option d (`git revert HEAD`) adds a new commit reversing the last commit; it does not affect uncommitted working-tree changes.

## Question 2

**You committed a bug fix to your local `feature/x` branch (not yet pushed). What is the safest way to remove it and re-do it correctly?**

**Correct answer: b) `git reset --soft HEAD~1` then fix and re-commit**

Because the branch has not been pushed, rewriting it is safe. `git reset --soft HEAD~1` moves the branch pointer back one commit while leaving the files staged, so the previous work is preserved and you can fix the problem before committing again. Option a (`git revert HEAD`) would work functionally, but it adds an extra revert commit to a local branch you are still editing, which is unnecessary noise. Option c (`git push --force origin feature/x`) pushes the bad commit to the remote first and then someone else might pull it; it also does not fix the bug. Option d (delete and re-create the branch) loses all other commits on the branch.

## Question 3

**After an accidental `git reset --hard HEAD~3`, which command helps you recover the three commits?**

**Correct answer: b) `git reflog`**

The reflog records every move of HEAD in the local clone, including the hard reset and the three commits that preceded it. Running `git reflog` shows the commit IDs of the three "lost" commits, which can then be recovered with `git branch rescue HEAD@{n}`. Option a (`git log --all`) only follows reachable refs; after a hard reset the hidden commits are no longer reachable from any branch and will not appear. Option c (`git fsck --lost-found`) does list dangling commits, but only those that have not yet been garbage-collected; it is a last resort when the reflog itself is gone. Option d (`git stash list`) lists stashed snapshots; it has no relation to commits hidden by a reset.

## Question 4

**`git bisect run bash test.sh` treats a commit as "skip" when the script exits with:**

**Correct answer: c) 125**

Exit code 125 is the special bisect skip value. Git defines exit code 0 as "good" (the bug is not present), any value from 1 to 124 or 126-127 as "bad" (the bug is present), 125 as "skip" (this commit cannot be tested, perhaps because the build is broken for an unrelated reason), and 128 or higher as a fatal error that stops the whole bisect session. Exit 0 marks the commit good, exit 1 marks it bad, and exit 128 or above aborts.

## Question 5

**A merge commit M has two parents. `git revert -m 1 M` undoes changes relative to:**

**Correct answer: b) Parent 1 (the branch you were on when you merged)**

When you run `git merge feature/x` while on `main`, the resulting merge commit has parent 1 = the last commit on `main` (the mainline) and parent 2 = the last commit on `feature/x` (the merged-in branch). Specifying `-m 1` tells revert to treat parent 1 as the base, which means the revert undoes everything that `feature/x` contributed. Option a (the first commit in the repository) has no relation to merge parents. Option c (parent 2) would be unusual: it would revert main's own changes relative to the feature branch, which is almost never what is wanted. Option d (the merge base) is what a merge conflict resolver uses internally, not what `-m 1` selects.

## Question 6

**`git reset --soft TARGET` moves the branch pointer but:**

**Correct answer: c) Leaves the index unchanged (staged changes remain staged)**

`--soft` moves only the branch pointer (and HEAD). The index retains whatever was staged before the reset, so any changes from the "undone" commits appear as staged. This makes `--soft` useful for squashing the last N commits: reset back N, then commit once with a new message. Option a describes `--mixed` (the default), which resets the index to TARGET while leaving the working tree alone. Option b describes `--hard`, which resets both. Option d is incorrect; no reset mode deletes untracked files.

## Question 7

**What must you do FIRST when a secret has been committed and pushed?**

**Correct answer: c) Rotate (revoke and replace) the secret**

Rotation is the only action that makes the leaked value useless regardless of how many copies of history exist. Any clone, fork, CI cache or attacker that fetched the repository in the meantime retains the old commits; rewriting history does not reach those copies. Option a (running filter-repo) rewrites the main repository but leaves the secret active and usable in every copy. Option b (deleting the file in a new commit) leaves the secret in the previous commit's tree, visible to anyone who checks out that commit. Option d (force-pushing to remove the commit) rewrites the server copy but not existing clones, and the secret is still active until rotated.

## Question 8

**The reflog entry `main@{yesterday}` refers to:**

**Correct answer: c) Where main pointed approximately 24 hours ago**

Git's reflog accepts time-based suffixes: `main@{yesterday}`, `main@{2 hours ago}`, `main@{2026-11-01 09:00:00}`. These resolve to the reflog entry whose timestamp is closest to (but not after) the named time. Option a (the parent of the current main commit) is `main~1` or `main^`. Option b (where main pointed one move ago) is `main@{1}`, using an integer index not a time. Option d (the merge base) requires `git merge-base`, not reflog syntax.
