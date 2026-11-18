# L05 Practical Assignment — Reference Solution

```bash
# Problem 1: revert the bad merge and redo it correctly
BAD=$(git log --oneline | grep "Merge branch 'feature/timeout'" | head -1 | awk '{print $1}')
git revert -m 1 "$BAD" -m "revert: bad merge with committed markers"
git merge feature/timeout  # resolve conflicts properly this time
# Edit config/orders-api.yml, remove markers, keep both changes
git add config/orders-api.yml
git merge --continue

# Problem 2: replace health.sh with the correct (incoming) version
git show feature/pool:scripts/health.sh > scripts/health.sh
git add scripts/health.sh
git commit -m "fix: use incoming health.sh content (wrong side resolved)"

# Problem 3: delete legacy.conf as intended by feature/pool
git rm config/legacy.conf
git commit -m "fix: delete legacy.conf per feature/pool intention"

# Verify
git grep '<<<<<<<' && echo "MARKERS FOUND" || echo "No markers - clean"
bash tests/check.sh
```
