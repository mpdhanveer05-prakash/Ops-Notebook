---
id: C09-L13
course: C09
module: C09-M5
title: Protecting repositories - rules, owners, templates and signed commits
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C09-L12, C09-L09]
environment: saas-free
cost: "Free personal accounts and free organisation/group features only; no payment card"
tools: ["Git 2.4x", "gh CLI", "glab CLI"]
diagrams: []
labs: [C09-LAB13]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Protecting repositories - rules, owners, templates and signed commits

## 1. Lesson introduction

A new team member force-pushes to main and overwrites two days of work. A junior engineer merges their own pull request without a review. Someone commits a database password to a public repository. These are not hypotheticals; they happen on teams without repository rules.

Hosting platforms provide guardrails: branch protection rules or rulesets that prevent force-pushes and require reviews, CODEOWNERS files that route reviews automatically, templates that make opening a good pull request the path of least resistance, and commit signing that proves a commit came from a trusted identity.

This lesson configures all of these on GitHub and applies the closest available equivalent on GitLab and Bitbucket Cloud.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Open pull requests and manage branches | [C09-L09](L09_Pull_Requests_Merge_Requests_And_Code_Review.md) |
| Choose a branching strategy | [C09-L12](L12_Branching_Strategies.md) |

**Self-check:** What is the difference between a classic branch protection rule and a ruleset on GitHub?

## 3. Learning objectives

After this lesson you will be able to:

1. **Configure** branch protection or rulesets requiring reviews, passing status checks and linear history.
2. **Write** a CODEOWNERS file that routes reviews automatically.
3. **Add** PR/MR templates and a contributing guide.
4. **Sign** commits and tags with an SSH key and configure the platform to show verified badges.

## 4. Conceptual explanation

### 4.1 GitHub: branch protection rules vs rulesets

**Classic branch protection rules** (older; per-branch; available on all plans):
- Require pull request reviews before merging.
- Require status checks to pass.
- Restrict who can push directly.
- Prohibit force pushes.

**Rulesets** (newer; can apply to multiple branches by pattern; more granular):
- Stack with classic rules.
- Can require a minimum number of approvals by role.
- Support merge methods (require linear history, require squash, etc.).
- Available on free plans for public repositories; some features require paid plans for private repositories.

For this course, the lab uses classic branch protection rules (available on free personal accounts for private repositories when in a free organisation).

### 4.2 GitLab: protected branches and approval rules

In GitLab, protected branches are configured under Settings → Repository → Protected branches:
- **Allowed to merge / push**: roles (Maintainer, Developer, etc.) or specific users.
- **Allow force push**: off by default on protected branches.
- **Approval rules** (available on paid tiers): require N approvals from a list of users or groups.

On GitLab.com free tier, approval rules are limited. The closest equivalent to "require one review" is to set Allowed to merge to "Maintainers" and have everyone else work through MRs.

### 4.3 Bitbucket Cloud: branch restrictions and merge checks

Under Repository settings → Branch restrictions:
- Prevent direct pushes to main.
- Require a minimum number of approvals.
- Require passing pipelines.

Free-plan limits change over time (see the open question in the syllabus). Check the current Bitbucket pricing page for what is available without a premium plan.

### 4.4 CODEOWNERS

A `CODEOWNERS` file lists file patterns and the owner(s) responsible for reviewing changes to those files. When a PR touches a file, the named owners are automatically requested as reviewers.

```text
# .github/CODEOWNERS  (GitHub) or CODEOWNERS  (GitLab, top-level or docs/ or .gitlab/)
# File path patterns follow .gitignore syntax

/config/orders-api.yml   @orders-team
/config/inventory-api.yml @inventory-team
*.tf                     @infrastructure-team
*                        @devops-team   # fallback: everything else
```

On GitHub, `CODEOWNERS` goes in `.github/`, `docs/` or the repository root. On GitLab it goes in `.gitlab/`, `docs/` or the root.

### 4.5 PR and MR templates

Create `.github/PULL_REQUEST_TEMPLATE.md` (GitHub) or `.gitlab/merge_request_templates/Default.md` (GitLab) with a Markdown template. It is pre-filled in the description box when a PR/MR is opened.

```markdown
## Summary
<!-- One sentence: what does this PR do? -->

## Motivation
<!-- Why is this change needed? Link to the issue: Fixes #NNN -->

## How to test
<!-- Steps a reviewer can follow to verify the change -->

## Risks and rollback
<!-- Any risks? How to revert if needed? -->
```

### 4.6 Signed commits

Commit signing proves that the commit was made by the person who controls a specific key. Without signing, anyone can type any `user.name` and `user.email`.

**SSH signing** (simpler; Git 2.34+):

```bash
git config --global gpg.format ssh
git config --global user.signingKey ~/.ssh/id_ed25519.pub
git config --global commit.gpgsign true
```

GitHub and GitLab accept SSH-signed commits. Upload the same key (or a separate "signing key") to the platform under "SSH and GPG keys" with type "Signing Key".

**Verification:** `git log --show-signature` and `git verify-commit HEAD`. The platform shows a "Verified" badge on signed commits.

### Key terms

| Term | Meaning |
|---|---|
| Branch protection rule | A platform rule that prevents or requires specific actions on a branch |
| Ruleset | GitHub's newer, pattern-based version of branch protection; more granular than classic rules |
| CODEOWNERS | A committed file that maps path patterns to reviewers who are auto-requested |
| PR template | A Markdown file that pre-fills the PR/MR description box |
| Signed commit | A commit with a cryptographic signature proving the author's identity |
| Verified badge | The green "Verified" indicator a platform shows for a commit with a valid signature |

## 5. Architecture and working principles

### 5.1 How branch protection prevents direct pushes

When a push arrives at the platform, it checks the branch protection rules:

1. Is the destination branch protected?
2. Does the push skip a required status check? → Reject.
3. Is it a force-push to a no-force-push branch? → Reject.
4. Is the pusher not in the allowed-to-push list? → Reject.
5. Has it been reviewed and approved? → Allow merge.

A direct commit to `main` from the command line (`git push origin main`) is treated as a push, not a PR. It is blocked by "Restrict who can push" and "Require pull request reviews" rules.

### 5.2 Commit signing verification chain

```text
Engineer's machine                   Platform
─────────────────                    ────────────────────────────────
git commit (signed with SSH key)
    │
    ▼
commit object has 'gpgsig' header
    │
    ▼
git push origin main
    │
    ▼
                              Platform knows the engineer's public key
                              (registered as a signing key)
                                   │
                                   ▼
                              Verify signature → show "Verified" badge
```

If the key is not registered or the signature does not match, the platform shows "Unverified".

## 6. Real-world engineering examples

**The force-push incident.** At a fintech company, a developer ran `git push --force origin main` after a failed rebase. The command succeeded because main had no protection rules. The last 18 hours of commits — including a compliance-required audit trail — were overwritten. Recovery required contacting every developer for their local copies. After that incident the team enabled "Prohibit force pushes" on main within the hour. No further incidents.

**CODEOWNERS saves a review.** An engineer submitted a PR that changed the Kubernetes deployment manifests in `deploy/k8s/`. Without CODEOWNERS the PR was reviewed by a backend developer who approved it without noticing that a container image tag was pinned to `latest`. The DevOps team was not requested. The team added `deploy/**  @devops-team` to CODEOWNERS. All subsequent changes to the manifests are automatically reviewed by the right people.

## 7. Technical demonstration

### 7.1 Create a free GitHub organisation and configure protection

```bash
# Create the organisation at github.com (web UI)
# Then push brewbase-ops to it
gh repo create my-org/brewbase-ops --private --source . --push

# Configure classic branch protection via gh API
gh api --method PUT repos/my-org/brewbase-ops/branches/main/protection \
  --input - <<'EOF'
{
  "required_status_checks": null,
  "enforce_admins": true,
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
```

### 7.2 Add CODEOWNERS and a PR template

```bash
mkdir -p .github
cat > .github/CODEOWNERS <<'EOF'
# CODEOWNERS: auto-assign reviewers
/config/   @devops-team
*.tf       @infrastructure-team
*          @devops-team
EOF

cat > .github/PULL_REQUEST_TEMPLATE.md <<'EOF'
## Summary
<!-- One sentence -->

## Motivation
<!-- Why? Fixes #NNN -->

## How to test
<!-- Steps to verify -->

## Risks and rollback
<!-- Any risks? -->
EOF

git add .github/
git commit -m "chore: add CODEOWNERS and PR template"
git push origin main
```

### 7.3 Enable SSH commit signing

```bash
git config --global gpg.format ssh
git config --global user.signingKey "$(cat ~/.ssh/id_ed25519.pub)"
git config --global commit.gpgsign true

echo "test" >> README.md
git add README.md && git commit -m "test: signed commit"
git log --show-signature -1
# look for "Good signature from..."
```

Then on GitHub: Settings → SSH and GPG keys → New SSH key → Key type: Signing Key.

## 8. Hands-on lab

The full lab is in [`../labs/LAB13_Lock_Down_Main/README.md`](../labs/LAB13_Lock_Down_Main/README.md).

- **Objective:** create a free GitHub organisation repository with a ruleset requiring one review, a status check and signed commits; add CODEOWNERS, PR and issue templates; apply the closest free equivalent on GitLab.
- **Environment:** saas-free; free personal accounts; no payment card; 50–65 minutes.
- **Validation:** three blocked attempts (direct push, unsigned commit, self-approval) and one merged signed-and-reviewed PR.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Required review blocks even the repository owner | `enforce_admins: true` applies rules to everyone | Set `enforce_admins: false` if the owner needs to bypass for emergencies; document the policy |
| CODEOWNERS file not auto-requesting reviewers | File in wrong location or syntax error | GitHub: `.github/CODEOWNERS` or root; check with `gh api repos/org/repo/contents/.github/CODEOWNERS` |
| Commits show "Unverified" after enabling SSH signing | Signing key not registered as "Signing Key" on the platform | In GitHub settings, change key type to "Signing Key" (not "Authentication Key") |
| `git commit` fails with "gpg: signing failed: No such file or directory" | `gpg.format` set to `openpgp` but no GPG agent | Use `git config --global gpg.format ssh` for SSH signing |
| PR template not shown for new PRs | File committed after the PR was opened | Only affects new PRs; existing drafts do not update |

## 10. Best practices

- **Enable "Require pull request reviews" and "Prohibit force pushes" on main before the team grows.** Retrofitting is harder.
- **Use CODEOWNERS** for every directory with security, compliance or infrastructure impact.
- **Keep the PR template short.** A four-section template (Summary, Motivation, How to test, Risks) covers 90% of cases. A twenty-section template gets ignored.
- **Sign commits with SSH keys** (simpler setup than GPG) and register the signing key separately from the authentication key.
- **Document what is and is not free** at the platform's pricing page, with the date, in CONTRIBUTING.md. Paid-plan features change.

## 11. Knowledge check

1. **(Multiple choice)** On GitHub, a "ruleset" differs from a classic branch protection rule because:
   a) Rulesets cannot require reviews. *b) Rulesets can apply to multiple branches by pattern and are more granular. c) Rulesets are only available for public repositories. d) Rulesets replace CODEOWNERS.
   - Correct: **b**

2. **(Multiple choice)** A CODEOWNERS entry `*.tf @infrastructure-team` means:
   a) The infrastructure team owns every file. *b) Any change to a `.tf` file auto-requests the infrastructure team as reviewer. c) Only the infrastructure team can commit `.tf` files. d) `.tf` files are protected from deletion.
   - Correct: **b**

3. **(Multiple choice)** To enable SSH commit signing, the minimum configuration is:
   a) `git config gpg.format gpg` b) `git config commit.gpgsign true` *c) `gpg.format ssh`, `user.signingKey` (public key), and `commit.gpgsign true` d) Register the key on GitHub and that is all.
   - Correct: **c**

4. **(Multiple choice)** A commit shows "Unverified" on GitHub even though the engineer has SSH signing configured. The most likely cause is:
   a) The key is too old. b) SSH signing is not supported on GitHub. *c) The signing key is not registered on the platform as a "Signing Key" (vs "Authentication Key"). d) The commit was made before signing was enabled.
   - Correct: **c**

5. **(Multiple choice)** A PR template at `.github/PULL_REQUEST_TEMPLATE.md`:
   a) Pre-fills the PR title. *b) Pre-fills the PR description when a new PR is opened. c) Prevents opening a PR without all sections filled in. d) Requires a reviewer to approve each section.
   - Correct: **b**

6. **(Practical)** Write the `CODEOWNERS` entry that auto-assigns `@security-team` for any file under `config/secrets/`.
   - `/config/secrets/   @security-team`

7. **(Scenario)** A developer tries `git push origin main` directly. The push is rejected with "protected branch hook declined". What specific protection caused this, and how should they proceed?
   - Direct pushes to main are blocked by "Require pull request reviews" or "Restrict who can push". They should create a feature branch (`git switch -c fix/my-change`), push that branch, and open a pull request.

8. **(Practical)** Write the `git config` commands to enable SSH commit signing using the key at `~/.ssh/id_ed25519.pub`.
   - `git config --global gpg.format ssh`, `git config --global user.signingKey ~/.ssh/id_ed25519.pub`, `git config --global commit.gpgsign true`

Answers with explanations: [`../exercises/L13_answers.md`](../exercises/L13_answers.md)

## 12. Practical assignment

**Harden the Brewbase repository.** On GitHub:

1. Create a free organisation and push `brewbase-ops` to it.
2. Enable branch protection on `main`: require one review, prohibit force pushes, require linear history and signed commits.
3. Add a `.github/CODEOWNERS` file: `config/` → `@your-username`, `scripts/` → `@your-username`, fallback `*` → `@your-username`.
4. Add a PR template with four sections.
5. Test: attempt a direct push (should be rejected), attempt an unsigned commit in a PR (should show "Unverified"), attempt to self-approve (should be blocked if enforce_admins is on and you have no second account).
6. Merge one properly signed and reviewed PR.
7. Record what Bitbucket Cloud's free plan allows for branch protection (check the current pricing page and document the date).

Hints: [`../exercises/L13_hints.md`](../exercises/L13_hints.md) · Solution: [`../exercises/L13_solution.md`](../exercises/L13_solution.md)

## 13. Lesson summary

- **Branch protection rules / rulesets** prevent direct pushes, require reviews and status checks, and prohibit force pushes on main.
- **CODEOWNERS** maps path patterns to auto-requested reviewers; it travels with the repository and cannot be bypassed.
- **PR/MR templates** pre-fill the description and reduce the effort of writing a good PR.
- **SSH commit signing** proves the author's identity; register the signing key on the platform separately from the authentication key.
- Free-plan feature availability changes; always check the current pricing page and record the date.

## 14. Further learning

Optional. This lesson is complete without these.

- [GitHub Docs: about protected branches](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches)
- [GitHub Docs: about CODEOWNERS](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/about-code-owners)
- [GitLab Docs: protected branches](https://docs.gitlab.com/ee/user/project/protected_branches.html)
- [Git Docs: signing your work](https://git-scm.com/book/en/v2/Git-Tools-Signing-Your-Work): SSH and GPG signing options.
