# L09 Practical Assignment — Hints

**Hint 1 (GitHub PR):**
Push your branch: `git push -u github feature/orders-api-retry`. Then: `gh pr create --title "feat(orders-api): add retry count" --base main --head feature/orders-api-retry`. To apply a suggestion: visit the PR on github.com and click "Commit suggestion".

**Hint 2 (GitLab MR):**
Push to the GitLab remote: `git push -u gitlab feature/inventory-api-change`. Then `glab mr create`. For merge commit: in the MR page, uncheck "Squash commits" and use the "Merge" button.

**Hint 3 (Bitbucket PR):**
Push to Bitbucket: `git push -u bitbucket feature/health-script`. Open the PR in the Bitbucket UI. For rebase: select "Rebase" from the merge strategy dropdown before clicking Merge.

**Hint 4 (merge-methods.md):**
After merging all three, run `git fetch --all && git log github/main --oneline -5`, similar for gitlab/main and bitbucket/main. Notice the difference: squash = 1 commit for the feature; merge commit = 2 parents visible with `--graph`; rebase = linear commits with no merge commit.
