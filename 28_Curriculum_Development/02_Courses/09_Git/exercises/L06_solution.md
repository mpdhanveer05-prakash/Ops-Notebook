# L06 Practical Assignment — Reference Solution

```bash
# Step 1: rebase onto main
git switch feature/ops-cleanup
git rebase main
# resolve conflict if any, then:
git add <conflicted-file>
git rebase --continue

# Step 2: interactive rebase to squash, drop, reorder
git rebase -i main
# In the editor:
# pick <hash-config>  feat(config): update timeouts
# pick <hash-script>  feat(scripts): add health endpoint
# fixup <hash-typo>   fix typo in script
# drop <hash-wip1>    WIP
# drop <hash-wip2>    WIP
# drop <hash-wip3>    WIP
# reword <hash-last>  chore: update docs
# (reorder as needed: config before script)

# Step 3: verify
git log --oneline main..feature/ops-cleanup
# should show 3 commits with Conventional Commits messages

# Step 4: cherry-pick onto release branch
HASH=$(git log main --oneline | grep "rollback" | head -1 | awk '{print $1}')
git switch release/2.1
git cherry-pick -x "$HASH"
git log --oneline -1
# should end with "(cherry picked from commit <hash>)"
```
