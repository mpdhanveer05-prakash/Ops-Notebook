# L15 Practical Assignment — Hints

**Hint 1 (Two features):**
Follow the cycle: `gh issue list` → `git switch -c feat/ISSUE-NNN-...` → commit (signed with `-S` or auto-signed) → `git push` → `gh pr create` → reviewer approves → `gh pr merge --squash --delete-branch`.

**Hint 2 (Hotfix release):**
`git switch -c release/1.0 v1.0.0` (or from a previous tag). Fix, commit. `git tag -a v1.0.1 -m "..."`. Push branch and tag. Cherry-pick to main: `git switch main && git cherry-pick -x <hash>`. Open PR for the cherry-pick.

**Hint 3 (Force-push recovery):**
`git reflog show origin/<bot-branch>` — look for the SHA before the bot's force-push. `git fetch origin <sha>`. `git switch -c recovery/<name> FETCH_HEAD`. Push and open a PR.

**Hint 4 (Bad merge revert):**
`git log --oneline --merges -3` to find the bad merge. `git switch -c revert/bad-merge`. `git revert -m 1 <hash> --no-edit`. Push. Open PR, merge.

**Hint 5 (Retrospective):**
Use `git log --oneline --all --graph` to review what happened. Write three sections: (1) what the workflow caught, (2) the two most disruptive incidents, (3) one recommended process improvement.
