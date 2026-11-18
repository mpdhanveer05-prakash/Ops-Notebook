# L13 Practical Assignment — Reference Solution

```bash
# 1. Create organisation repo (web UI for org creation, then:)
gh repo create my-org/brewbase-ops --private --source . --push

# 2. Enable SSH signing
git config --global gpg.format ssh
git config --global user.signingKey "$(cat ~/.ssh/id_ed25519.pub)"
git config --global commit.gpgsign true
# Register key on GitHub: Settings → SSH keys → New → Signing Key

# 3. Branch protection via API
gh api --method PUT repos/my-org/brewbase-ops/branches/main/protection \
  --input - <<'EOF'
{
  "required_status_checks": null,
  "enforce_admins": false,
  "required_pull_request_reviews": {
    "required_approving_review_count": 1,
    "dismiss_stale_reviews": true
  },
  "restrictions": null,
  "required_linear_history": true,
  "allow_force_pushes": false,
  "allow_deletions": false
}
EOF

# 4. CODEOWNERS and PR template
mkdir -p .github
echo "config/   @$(gh api user | jq -r .login)" > .github/CODEOWNERS
echo "scripts/  @$(gh api user | jq -r .login)" >> .github/CODEOWNERS
echo "*         @$(gh api user | jq -r .login)" >> .github/CODEOWNERS

cat > .github/PULL_REQUEST_TEMPLATE.md <<'EOF'
## Summary
<!-- One sentence: what does this PR do? -->

## Motivation
<!-- Why? Fixes #NNN -->

## How to test

## Risks and rollback
EOF

git add .github/ && git commit -m "chore: add CODEOWNERS and PR template"
git push origin main

# 5. Test: direct push
git switch -c test/direct && echo test > test.txt && git add . && git commit -m "test" && git switch main
git push origin main  # should be rejected

# 6. Merge a properly reviewed PR
git switch -c feat/signed-example
echo "signed: true" >> config/orders-api.yml
git add . && git commit -m "feat: example signed commit"
git push -u origin feat/signed-example
gh pr create --title "feat: example signed commit" --body "Fixes #1." --base main
# Have reviewer approve (second account or study partner)
gh pr merge --squash --delete-branch
```
