# LAB13 — Lock Down Main

**Course:** C09 · **Lab ID:** C09-LAB13 · **Automation:** manual  
**Tier:** saas-free · **Cost:** Free personal accounts and free organisation/group features only; no payment card  
**Time:** 50–65 minutes

## Scenario

Create a free GitHub organisation repository for `brewbase-ops` with a ruleset (or classic protection) requiring one review, prohibiting force pushes and requiring signed commits on main. Add a CODEOWNERS file and PR/MR templates. Apply the closest free equivalent on GitLab.com and record what Bitbucket Cloud's free plan allows.

## Tasks

1. Create a free organisation on GitHub and push `brewbase-ops` to it.
2. Enable SSH commit signing (section 7.3 of the lesson). Register the signing key on GitHub.
3. Configure classic branch protection on `main`: one required review, no force pushes, linear history required.
4. Add `.github/CODEOWNERS` and `.github/PULL_REQUEST_TEMPLATE.md`. Commit and push.
5. Test all three blocked actions:
   - Direct push to main (should be rejected).
   - Open a PR with an unsigned commit (should show "Unverified" but not block; note this for step 6).
   - Attempt to self-approve a PR (should be blocked).
6. Merge one properly signed and reviewed PR (second account or study partner required for the approval).
7. On GitLab.com: set the equivalent protected branch setting and add a CODEOWNERS file.
8. On Bitbucket Cloud: check the current free plan limits for branch restrictions and record them in `docs/platform-protection.md`.

## Success criteria

- Three blocked attempts documented.
- One merged signed and reviewed PR.
- CODEOWNERS and PR template committed.
- `docs/platform-protection.md` exists with Bitbucket free plan limits and date.

## Cleanup

```bash
# GitHub: archive or delete the organisation repository
# GitLab: delete the project
# Bitbucket: no changes to undo
```
