# L10 Practical Assignment — Reference Solution

```bash
# 1. Tag v1.0.0 with changelog
git log --format="- %s" HEAD | grep -E "^- (feat|fix)" > /tmp/changelog.txt
cat > CHANGELOG.md <<EOF
# Changelog

## [1.0.0] - $(date +%Y-%m-%d)

$(cat /tmp/changelog.txt)
EOF
git add CHANGELOG.md && git commit -m "docs: add changelog for v1.0.0"
git tag -a v1.0.0 -m "Release v1.0.0"
git push origin main v1.0.0

# 2. Add v1.1.0 work on main
echo "retry_count: 3" >> config/orders-api.yml
git add . && git commit -m "feat(orders-api): add retry count"
echo "pool_size: 10" >> config/inventory-api.yml
git add . && git commit -m "feat(inventory-api): increase pool size"

# 3. Create release/1.0 from tag
git switch -c release/1.0 v1.0.0
git push -u origin release/1.0

# 4. Hotfix on release/1.0
sed -i 's/timeout: 30/timeout: 60/' config/orders-api.yml
git add . && git commit -m "fix(orders-api): correct timeout value"
git tag -a v1.0.1 -m "Hotfix v1.0.1: correct timeout"
git push origin release/1.0 v1.0.1

# 5. Cherry-pick fix to main
HASH=$(git log --oneline -1 release/1.0 | awk '{print $1}')
git switch main
git cherry-pick -x "$HASH"
git push origin main

# Verify
git log --oneline --graph --all | head -20
```
