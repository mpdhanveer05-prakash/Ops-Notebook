# L13 Practical Assignment — Hints

**Hint 1 (GitHub organisation):**
Create a free org at github.com/organizations/new. Push: `gh repo create my-org/brewbase-ops --private --source . --push`.

**Hint 2 (Branch protection via API):**
Use the `gh api` command from the Technical Demonstration section 7.1. Set `required_approving_review_count: 1` and `allow_force_pushes: false`.

**Hint 3 (SSH signing):**
See section 7.3. Register the signing key at GitHub Settings → SSH and GPG keys → New SSH key → Key type: Signing Key.

**Hint 4 (Test self-approval):**
On a free personal account, GitHub does not allow you to approve your own PR. Try it: open a PR from a feature branch, click Approve on your own PR. The platform should block it.

**Hint 5 (Bitbucket free plan check):**
Go to bitbucket.org/product/pricing. Look for "Branch restrictions" and "Merge checks" in the Free plan column. Record the date and what is available.
