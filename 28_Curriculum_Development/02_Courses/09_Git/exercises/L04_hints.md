# C09-L04 Practical assignment: hints

The assignment simulates a week of Brewbase development: three branches, three merges, one conflict to resolve. Open hints one at a time.

<details><summary>Hint 1: producing a fast-forward merge (Task 1)</summary>

A fast-forward is possible when the target branch (main) has not received any new commits since the branch point. After creating `feature/timestamp-logging` and committing, switch back to main without committing anything on main:

```bash
git switch -c feature/timestamp-logging
# edit worker.sh, then:
git add worker.sh && git commit -m "feat: add timestamp logging"
git switch main
git merge feature/timestamp-logging   # should say "Fast-forward"
```

Confirm: `git log --oneline --graph` shows main and the feature tip at the same commit, with no merge commit node.
</details>

<details><summary>Hint 2: forcing a merge commit with --no-ff (Task 2 — first part)</summary>

Even if a fast-forward were possible, `--no-ff` forces Git to create a merge commit:

```bash
git switch main
git merge --no-ff feature/retry-logic -m "merge: add retry logic to config"
```

After the merge, `git log --graph --oneline` shows a fork and rejoin, with a merge node — even if `feature/retry-logic` was a straight-line extension of main.

If both branches modified `config/app.conf`, you will also get a conflict. See Hint 3.
</details>

<details><summary>Hint 3: resolving a conflict in config/app.conf</summary>

When both branches edit the same file, `git merge` stops and marks the conflict:

```text
<<<<<<< HEAD
LOG_LEVEL=info
=======
MAX_RETRIES=3
>>>>>>> feature/retry-logic
```

To keep both lines, edit the file so it reads:

```text
LOG_LEVEL=info
MAX_RETRIES=3
```

Remove the conflict markers completely (`<<<<<<<`, `=======`, `>>>>>>>`), then stage and complete the merge:

```bash
git add config/app.conf
git merge --continue    # or: git commit
```

Verify no markers remain: `grep -c '<<<<<<<' config/app.conf` should print `0`.
</details>

<details><summary>Hint 4: choosing a compromise value in a conflict (Task 3)</summary>

For Task 3, both main and `feature/health-endpoint` changed `timeout=10` to different values. The conflict looks like:

```text
<<<<<<< HEAD
timeout=60
=======
timeout=30
>>>>>>> feature/health-endpoint
```

To resolve with the compromise value `timeout=45`, replace the entire conflict block with just:

```text
timeout=45
```

Then stage and complete:

```bash
git add config/app.conf
git commit   # accept the default merge commit message
```
</details>

<details><summary>Hint 5: deleting merged branches and verifying the graph</summary>

After all three merges:

```bash
git branch --merged main       # should list all three feature branches
git branch -d feature/timestamp-logging feature/retry-logic feature/health-endpoint
git log --oneline --graph --all --decorate
```

You should see at least two merge nodes (one for `--no-ff` and one for the conflicting three-way merge). The `feature/timestamp-logging` merge was a fast-forward, so its merge node only appears if you used `--no-ff`.
</details>
