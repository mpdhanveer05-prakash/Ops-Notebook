# L15 Practical Assignment — Reference Solution

```bash
# Feature 1
gh issue list
git switch -c feat/ISSUE-1-retry-logic
echo "retry: 3" >> config/orders-api.yml
git add . && git commit -m "feat(orders-api): add retry count — Fixes #1"
git push -u origin feat/ISSUE-1-retry-logic
gh pr create --title "feat(orders-api): add retry count" \
  --body "Fixes #1. Adds retry_count. Test: check orders-api config."
# (reviewer approves)
gh pr merge --squash --delete-branch

# Feature 2
git switch -c feat/ISSUE-2-pool-size main
echo "pool: 10" >> config/inventory-api.yml
git add . && git commit -m "feat(inventory-api): increase pool size — Fixes #2"
git push -u origin feat/ISSUE-2-pool-size
gh pr create --title "feat(inventory-api): increase pool size" \
  --body "Fixes #2. Increases DB pool for throughput."
# (reviewer approves)
gh pr merge --squash --delete-branch

# Hotfix v1.0.1
git switch -c release/1.0 v1.0.0
sed -i 's/timeout: 30/timeout: 60/' config/orders-api.yml
git add . && git commit -m "fix(orders-api): correct timeout value"
git tag -a v1.0.1 -m "Hotfix v1.0.1: correct timeout"
git push origin release/1.0 v1.0.1
HASH=$(git log --oneline -1 release/1.0 | awk '{print $1}')
git switch main && git switch -c feat/cherry-pick-timeout-fix
git cherry-pick -x "$HASH"
git push -u origin feat/cherry-pick-timeout-fix
gh pr create --title "fix: cherry-pick timeout fix from v1.0.1" --base main
# (reviewer approves)
gh pr merge --squash --delete-branch

# Recovery from force-push
git reflog show origin/feature/bot-feature | head -5
OLD_SHA=$(git reflog show origin/feature/bot-feature | awk 'NR==2{print $1}')
git fetch origin "$OLD_SHA"
git switch -c recovery/bot-feature FETCH_HEAD
git push -u origin recovery/bot-feature
gh pr create --title "recovery: restore bot feature" --base main

# Revert bad merge
BAD=$(git log --oneline --merges -1 | awk '{print $1}')
git switch -c revert/bad-merge main
git revert -m 1 "$BAD" --no-edit
git push -u origin revert/bad-merge
gh pr create --title "revert: bad merge that broke main" --base main

# Retrospective
mkdir -p docs
cat > docs/retrospective.md <<'EOF'
# Team Workflow Rehearsal — Retrospective

## What the workflow caught

The required review prevented a configuration error from reaching main: a reviewer spotted
a missing environment variable in the pool-size PR during review. Without the review requirement,
it would have been deployed and caused a startup failure.

Signed commits made it possible to verify that all commits on the release branch came from
known team members, satisfying our audit requirement.

## Two most disruptive incidents

1. **The force-push on the release branch.** The bot's force-push removed two commits from
   `feature/bot-feature`. Recovery required checking the local reflog and fetching by SHA.
   Time lost: approximately 15 minutes.

2. **The bad merge that broke main.** The bot merged a change with a syntax error. Because main
   is protected, we could not reset; we had to `git revert -m 1`, push to a branch and go
   through a review cycle. The review added 10 minutes but was valuable: the reviewer spotted
   that the revert also removed an intentional change that needed to be preserved separately.

## Recommended process improvement

Add `release/*` branches to the branch protection rules immediately when the release branch is
created, not after the first incident. The force-push on the bot's feature branch would have been
prevented entirely on a protected branch.
EOF
git add docs/retrospective.md
git commit -m "docs: add team workflow retrospective"
git push origin main
```
