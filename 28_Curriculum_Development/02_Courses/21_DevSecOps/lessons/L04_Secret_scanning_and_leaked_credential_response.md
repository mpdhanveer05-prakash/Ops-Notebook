---
id: C21-L04
title: "Secret scanning and leaked-credential response"
course: C21
module: C21-M2
lesson_number: 4
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Secrets in source code are the most common and most damaging form of credential exposure. A single committed AWS key can cost millions in compute bills and expose all stored data within hours. This lesson teaches how secrets end up in repositories (not just current commits — also images, CI logs, and client bundles), how to prevent them with Gitleaks as a pre-commit hook and a CI scanner, how to write custom rules, and how to execute the correct incident response when a secret is confirmed leaked.

## 2. Prerequisites

- C21-L01: Secure delivery as an engineering system
- C09-L11: Git hooks and automation

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Configure Gitleaks as a pre-commit hook and as a CI job that scans full history
2. Write a custom Gitleaks rule and a justified allowlist entry
3. Execute a leaked-credential runbook in the correct order: revoke, rotate, assess, clean
4. Compare pattern-based scanning with verified scanning (TruffleHog) and platform push protection

## 4. Conceptual explanation

### How secrets leak

Secrets appear in repositories through multiple paths:

| Path | Example | How it's found |
|---|---|---|
| **Committed files** | `.env` file checked into git | Gitleaks history scan |
| **Configuration templates** | `config.example.yml` with real credentials | Pattern scan |
| **CI/CD logs** | `echo $DATABASE_URL` in a debug step | Log scraping tools |
| **Container image layers** | `RUN export API_KEY=...` in a Dockerfile | Trivy image scan (secrets mode) |
| **Compiled client bundles** | API key hardcoded in JavaScript | SAST in IDE; manual review |
| **Git history** | Secret committed and then deleted in next commit | Full-history scan; still present in git objects |

**Key fact:** Deleting a file or adding a new commit that removes a secret does **not** remove it from git history. The secret is still present in every commit before the deletion. A full-history scan (`--log-opts --all`) finds it.

### Gitleaks

Gitleaks is an open-source SAST tool for detecting secrets in git repositories. It uses regular expressions (and optionally entropy checks) against git history, staged changes, or arbitrary files.

**Rule anatomy:**
```toml
[[rules]]
id = "brewbase-db-url"
description = "Brewbase database URL with embedded password"
regex = '''DATABASE_URL=postgresql://[^:]+:[^@]+@'''
keywords = ["DATABASE_URL"]
[rules.allowlist]
  regexes = [
    '''DATABASE_URL=postgresql://user:CHANGE_ME@'''
  ]
```

**Allowlist entries must be justified:** Every `allowlist` entry removes a potential detection. Justification must state why the match is not a real secret (e.g., "placeholder value in example config," "test fixture," "already rotated"). Add justification as a comment in the config.

### TruffleHog: verified scanning

TruffleHog goes beyond pattern matching — it actively validates secrets against provider APIs. A finding from TruffleHog marked `Verified: true` means the credential was confirmed active at scan time. This is a stronger signal than pattern-only scanning.

| Tool | Approach | False positive rate | Active verification |
|---|---|---|---|
| Gitleaks | Regex + entropy | Low–medium | No |
| TruffleHog | Regex + API verification | Very low (for verified) | Yes |
| GitHub push protection | Patterns + partner verification | Very low | Yes (for partner patterns) |

### The leaked-credential runbook: revoke first

**Always revoke before anything else.** A common mistake is to immediately try to rewrite git history (to "hide" the secret) before revoking. This wastes time — the secret is still active during the rewrite — and history rewriting can fail or introduce new problems.

```
1. REVOKE: Invalidate the secret at the provider (AWS: deactivate key; GitHub: revoke PAT; database: drop user)
2. ROTATE: Generate a new secret and deploy it (replace the old one everywhere it was used)
3. ASSESS: Check provider logs for unauthorized use since the first exposure commit
4. CLEAN: Rewrite history to remove the secret (git filter-repo); force-push; notify all forks
```

### git filter-repo: rewriting history

`git filter-repo` is the successor to `git filter-branch`. It rewrites commit history to remove files or content:

```bash
# Remove a file from all history
git filter-repo --path .env --invert-paths

# Remove a secret value from all files in all history
git filter-repo --replace-text <(echo 'my-secret==>REDACTED')
```

**Limitations:**
- Rewrites all commit SHAs after the affected commit
- All collaborators must re-clone or re-base
- GitHub/GitLab may need a force-push to the default branch (requires admin)
- GitHub caches objects for 90 days even after force-push — the commit may be retrievable by SHA for that period

## 5. Architecture and working principles

```mermaid
sequenceDiagram
    participant DEV as Developer
    participant HOOK as Gitleaks\npre-commit hook
    participant REPO as Git repository
    participant CI as CI scanner\n(Gitleaks full history)
    participant ALERT as Security alert

    DEV->>HOOK: git commit (staged changes)
    HOOK->>HOOK: Scan staged diff for secrets
    HOOK->>DEV: BLOCKED: found secret in .env

    DEV->>HOOK: git commit (after removing secret)
    HOOK->>HOOK: No findings
    HOOK->>REPO: Commit accepted

    CI->>REPO: Pull full history (--log-opts --all)
    CI->>CI: Scan all commits
    CI->>ALERT: Finding: historic commit abc1234 has DATABASE_URL secret
    ALERT->>DEV: Slack/email notification

    Note over DEV: Incident response
    DEV->>DEV: 1. REVOKE key at provider
    DEV->>DEV: 2. ROTATE: new key deployed
    DEV->>DEV: 3. ASSESS: check provider logs
    DEV->>DEV: 4. CLEAN: git filter-repo
```

## 6. Real-world engineering examples

**The key that was rotated but not revoked:** A developer found a leaked AWS key in a repository's git history. Following their company's runbook, they rotated the key (created a new one) and updated all services. They forgot to deactivate the old key. An attacker had been using the old key (from monitoring the repository) for 3 days before the rotation. After the rotation, the attacker continued using the old key — which was still active — for another 2 weeks until the developer noticed unusual spend. Post-incident: "Revoke first" was added as step 1 in bold to the runbook.

**The CI log that was public:** A startup used a public CI service for their open-source project. A developer added a debugging step: `echo "Database URL: $DATABASE_URL"`. The CI output was publicly visible. A web scraper designed for credential harvesting from public CI logs found and used the database URL within 48 hours. The database contained user email addresses. The key difference from a code commit: CI logs are not in git history, so `git filter-repo` does not help. The fix: delete the CI run log immediately, rotate the credential, and add a CI lint step that blocks `echo` statements containing variable names matching secret patterns.

**The Docker image with 14 secrets:** A security team ran `trivy image --scanners secret` against their production images as part of a security review. They found 14 secrets across 6 images — API keys, an internal service password, and an SMTP credential — all embedded in image layers via `ENV` and `RUN` statements in Dockerfiles. None of these appeared in git history (they were in environment variables in the Docker build, not in source files). Post-incident: Trivy secrets scanning added to the image build pipeline.

## 7. Technical demonstration

```bash
# Install Gitleaks (Linux/macOS)
brew install gitleaks  # or download binary from GitHub releases

# Install as a pre-commit hook using the pre-commit framework
cat > .pre-commit-config.yaml << 'EOF'
repos:
  - repo: https://github.com/gitleaks/gitleaks
    rev: v8.21.2
    hooks:
      - id: gitleaks
EOF

pre-commit install  # installs the hook

# Test: stage a file with a fake secret
echo 'AWS_SECRET_KEY=wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY' > test.env
git add test.env
git commit -m "test"
# → Gitleaks blocks the commit: "aws-access-token"

# CI scan: full history
gitleaks detect --source=. --log-opts="--all" --report-path=gitleaks-report.json

# Custom rule for Brewbase database URL
cat > .gitleaks.toml << 'EOF'
title = "Brewbase secret scanning rules"

[[rules]]
id = "brewbase-db-url"
description = "Brewbase PostgreSQL URL with embedded password"
regex = '''(?i)DATABASE_URL\s*=\s*postgresql://[^:]+:[^@]+@[^/]+/'''
keywords = ["DATABASE_URL", "database_url"]
severity = "Critical"
  [rules.allowlist]
    # Test fixture with placeholder value — not a real password
    regexes = ['''DATABASE_URL=postgresql://user:CHANGE_ME@''']
    commits = []

[[rules]]
id = "brewbase-jwt-secret"
description = "JWT signing secret"
regex = '''(?i)(jwt[_-]?secret|jwt[_-]?key)\s*[=:]\s*['"]?[a-zA-Z0-9+/]{20,}'''
keywords = ["jwt_secret", "JWT_SECRET"]
severity = "High"
EOF

gitleaks detect --source=. --config=.gitleaks.toml

# TruffleHog: verified scanning
trufflehog git file://. --only-verified --json | jq '.SourceMetadata'
# Only returns confirmed-active credentials

# Leaked credential runbook
# 1. REVOKE
aws iam update-access-key --access-key-id AKIA... --status Inactive
# Or for a database:
psql -c "REVOKE ALL PRIVILEGES ON DATABASE brewbase FROM leaked_user; DROP USER leaked_user;"

# 2. ROTATE
aws iam create-access-key --user-name brewbase-service  # new key
# Update in AWS Secrets Manager / Vault and redeploy

# 3. ASSESS
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=Username,AttributeValue=brewbase-service \
  --start-time "2026-10-01T00:00:00Z"

# 4. CLEAN (after revoke+rotate, not before)
pip install git-filter-repo
git filter-repo --replace-text <(echo 'wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY==>REDACTED_ROTATED_2026-11-24')
git push --force-with-lease origin main
```

## 8. Hands-on lab

See [labs/LAB04_secrets/README.md](../labs/LAB04_secrets/README.md).

**Goal:** A Brewbase repository contains a historic commit with a PostgreSQL password and a fake cloud key. Add Gitleaks pre-commit and CI scanning, find both secrets in history, rotate the database password in the local Compose stack, rewrite history on a copy, and prove with a re-scan that the repository is clean.

**Success criteria:**
- Gitleaks pre-commit hook installed; blocks a staged secret
- CI job finds both historic secrets and fails
- Database password rotated in Compose stack; orders-api connects with new credentials
- History rewritten on a copy; re-scan shows no findings
- Allowlist entry for the test fixture with justification comment

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Rotating before revoking | Attacker still uses old key after rotation | Always revoke first; rotation creates a new key but does not invalidate the old one |
| Shallow clone in CI | History scan finds no historic secrets | Add `fetch-depth: 0` to `actions/checkout` (GitHub Actions) |
| Rewriting history before assessing | Evidence of attacker access is lost | Assess CloudTrail / provider logs before rewriting; logs are time-stamped, not git-dependent |
| Allowlist without justification | Allowlist grows without review; real secrets suppressed | Require a comment above every allowlist entry explaining why it is safe |

## 10. Best practices

1. **Install Gitleaks as a pre-commit hook before the first commit** — retroactively scanning history is slower and more disruptive than stopping secrets at the commit stage.
2. **Scan full history in CI, not just the diff** — a secret committed 2 years ago is still a risk; full-history scanning finds it.
3. **Use TruffleHog for incident triage** — a TruffleHog `Verified: true` finding means the credential was confirmed active; that is the highest-priority response.
4. **Revoke before rotate, rotate before clean** — this is the only safe order; deviating from it leaves a window where the attacker still has access.
5. **Scan container images for secrets with Trivy** — secrets in image layers are not in git history; they require a separate scan.

## 11. Knowledge check

1. A developer deletes a file containing a secret and commits the deletion. The secret is:
   a) Permanently removed from the repository
   b) Still present in all commits before the deletion, accessible via git history
   c) Removed from git but still visible in GitHub's web interface
   d) Only accessible to users with admin access to the repository

2. The correct order for responding to a leaked credential is:
   a) Rotate → Assess → Revoke → Clean
   b) Clean → Revoke → Rotate → Assess
   c) Revoke → Rotate → Assess → Clean
   d) Assess → Revoke → Clean → Rotate

3. A Gitleaks `allowlist` entry for a test fixture:
   a) Permanently suppresses the finding for all matching patterns
   b) Removes the detection for a specific regex or commit, and must be justified
   c) Marks the finding as a false positive and closes the security ticket
   d) Prevents the pre-commit hook from scanning that file

4. TruffleHog with `--only-verified` differs from Gitleaks in that:
   a) It scans only verified (cryptographically signed) commits
   b) It actively validates matched credentials against provider APIs and only reports confirmed-active secrets
   c) It requires a TruffleHog API key to scan private repositories
   d) It scans only the most recent commit, not full history

**Answers:** 1-b, 2-c, 3-b, 4-b

## 12. Practical assignment

1. Write a Gitleaks custom rule that detects a Brewbase-specific pattern: a JWT signing secret stored as `JWT_SECRET=<value>` where the value is at least 32 characters. Include an allowlist entry for the test fixture value `JWT_SECRET=test-secret-change-me-in-prod`.
2. Write the full leaked-credential incident report for the lab scenario: (a) which secrets were found, (b) timeline of when they were committed, (c) what the revoke and rotate steps were, (d) what provider logs showed, (e) what history rewriting was done.
3. Research GitHub Advanced Security's secret scanning feature and GitHub's secret scanning push protection. What partner providers are supported for automatic push protection? How does push protection differ from post-commit scanning?

## 13. Lesson summary

Secrets leak through commits, CI logs, image layers, and compiled bundles. Gitleaks provides pre-commit and full-history scanning with custom rules and justified allowlists. TruffleHog adds active API verification for confirmed-active credentials. When a secret is confirmed leaked: revoke first, rotate second, assess provider logs third, clean history fourth. Rewriting history requires force-push and re-clone by all collaborators; GitHub may cache objects for 90 days. Scan container images separately with Trivy secrets mode — image-layer secrets are not in git history.

## 14. Further learning

- [Gitleaks documentation](https://github.com/gitleaks/gitleaks) — rules, config, pre-commit integration
- [TruffleHog](https://github.com/trufflesecurity/trufflehog) — verified scanning
- [git-filter-repo](https://github.com/newren/git-filter-repo) — history rewriting
- [GitHub secret scanning docs](https://docs.github.com/en/code-security/secret-scanning) — platform push protection
- [OWASP Credential Management Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Credential_Storage_Cheat_Sheet.html)
