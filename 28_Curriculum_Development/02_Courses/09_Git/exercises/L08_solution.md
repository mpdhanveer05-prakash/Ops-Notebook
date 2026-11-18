# L08 Practical Assignment — Reference Solution

```bash
# Assumes SSH keys are already registered on all three platforms

# Add remotes (replace 'asha' with your username)
git remote add github    git@github.com:asha/brewbase-ops.git
git remote add gitlab    git@gitlab.com:asha/brewbase-ops.git
git remote add bitbucket git@bitbucket.org:asha/brewbase-ops.git

# Push to all three
git push github main
git push gitlab main
git push bitbucket main

# Verify same commit on all three
git ls-remote github HEAD
git ls-remote gitlab HEAD
git ls-remote bitbucket HEAD
# All three lines should show the same SHA-1

# Create platforms.md
cat > docs/platforms.md <<EOF
# Platform Remotes

| Platform | Remote URL | Free-tier checked |
|---|---|---|
| GitHub | git@github.com:asha/brewbase-ops.git | $(date +%Y-%m-%d) |
| GitLab | git@gitlab.com:asha/brewbase-ops.git | $(date +%Y-%m-%d) |
| Bitbucket | git@bitbucket.org:asha/brewbase-ops.git | $(date +%Y-%m-%d) |
EOF

git add docs/platforms.md
git commit -m "docs: record platform remote URLs and free-tier check date"
git push github main
git push gitlab main
git push bitbucket main
```
