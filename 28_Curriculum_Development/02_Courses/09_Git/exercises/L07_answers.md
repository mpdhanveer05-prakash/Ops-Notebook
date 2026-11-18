# L07 Knowledge Check — Answers

1. **a** — A bare repository has only the `.git` directory contents (history, refs, objects), no working tree. This is intentional: nobody should edit files directly in a shared server repository.
2. **b** — `git rebase origin/main` replays local commits on top of the fetched state, producing a linear history. `git merge --ff-only` works only if no divergence exists.
3. **b** — `-u` (or `--set-upstream`) writes tracking information into `.git/config` so future `git push` and `git pull` know which remote branch to use.
4. **c** — Fetch the remote's new commits, integrate them (merge or rebase), then push again.
5. **b** — The two-dot range `A..B` shows commits reachable from B but not from A. `origin/main..main` = "what I have that the server does not".
6. `git remote set-url origin ssh://asha@ubu1/srv/git/brewbase-ops.git`
7. "Gone" means the remote-tracking branch no longer exists on the remote (the branch was deleted there or you ran `fetch --prune`). The local branch still exists. Options: recreate the remote branch (`git push -u origin main`) or delete the local tracking reference with `git branch --unset-upstream`.
8. `git config --global pull.rebase true` and `git config --global push.autoSetupRemote true`
