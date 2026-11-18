# L15 Knowledge Check — Answers

1. **a** — Your local `git reflog show origin/feature/payments` records the previous tip of the remote-tracking branch before the force-push updated it. The server does not expose its reflog to regular users.
2. **b** — `git revert -m 1` creates a new forward commit that reverses the changes introduced by the merge, using parent 1 (the mainline) as the "good" state. The merge commit itself stays in history.
3. **c** — On a protected branch you cannot force-push. The correct approach is `git revert -m 1`, push to a new branch and open a PR for review.
4. **c** — Closing keywords (`Fixes`, `Closes`, `Resolves`) close the linked issue only when the PR merges into the default branch of the repository. The keyword must be in the PR description or commit message (platform-dependent).
5. **c** — P03 requires the full protective workflow: branch protection, CODEOWNERS, PR template, signed commits and a release tag with notes. No LFS or self-hosted requirement is listed.
6. `git fetch origin abc1234` (fetches the object by SHA), then `git switch -c recovery/release-1.0 FETCH_HEAD`, then `git push -u origin recovery/release-1.0`. Then push directly to `release/1.0` (if allowed) or open a PR.
7. `git switch -c revert/bad-merge && git revert -m 1 abc1234 --no-edit && git push -u origin revert/bad-merge`
8. Protected main with CODEOWNERS and PR template; at least two merged PRs with reviews and signed commits; annotated release tag `v1.0.0` with release notes.
