# L09 Practical Assignment — Reference Solution

```bash
# GitHub: squash merge
git switch -c feature/orders-api-retry
echo "retry_count: 3" >> config/orders-api.yml
git add . && git commit -m "feat(orders-api): add retry count"
git push -u github feature/orders-api-retry
gh pr create --title "feat(orders-api): add retry count" \
  --body "Fixes #5. Adds retry_count to orders-api config." \
  --base main --head feature/orders-api-retry
# (reviewer leaves suggestion and approves)
gh pr merge --squash --delete-branch

# GitLab: merge commit
git switch -c feature/inventory-api-change
echo "pool_size: 10" >> config/inventory-api.yml
git add . && git commit -m "feat(inventory-api): increase pool size"
git push -u gitlab feature/inventory-api-change
glab mr create --title "feat(inventory-api): increase pool size" \
  --description "Increases pool size for better throughput." \
  --source-branch feature/inventory-api-change --target-branch main
# (review and approve on gitlab.com)
# In MR: uncheck squash, click Merge (creates merge commit)

# Bitbucket: rebase merge
git switch -c feature/health-script
echo "# health check v2" >> scripts/health.sh
git add . && git commit -m "feat(scripts): update health check header"
git push -u bitbucket feature/health-script
# Open PR on bitbucket.org, select Rebase, merge

# Comparison doc
cat > docs/merge-methods.md <<'EOF'
# Merge Method Comparison

Squash (GitHub): all feature commits become one on main. `git log --oneline`
shows a single commit. Good for small PRs; loses individual commit history.

Merge commit (GitLab): a merge commit with two parents appears on main.
`git log --graph` shows the feature branch line joining main.
Preserves full history; useful for bisect.

Rebase (Bitbucket): feature commits are replayed on main as individual commits,
no merge commit. `git log --oneline` looks linear. Best of both worlds for
small clean branches.
EOF
git add docs/merge-methods.md && git commit -m "docs: compare merge methods"
git push github main
git push gitlab main
git push bitbucket main
```
