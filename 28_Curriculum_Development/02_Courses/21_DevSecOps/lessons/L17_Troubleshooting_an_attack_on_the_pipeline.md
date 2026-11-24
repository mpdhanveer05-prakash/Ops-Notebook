---
id: C21-L17
title: "Troubleshooting: an attack on the pipeline"
course: C21
module: C21-M5
lesson_number: 17
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

A pipeline is an attack surface. Credentials in environment variables, action tags that can be pointed at malicious code, workflows that check out untrusted PR code with elevated privileges — these are not theoretical risks. This lesson starts from a deliberately compromised CI/CD environment: an unsigned image appeared in the registry and a deploy credential was used from an unknown runner. Working backwards through logs, registry metadata and signatures, the attack path is reconstructed, contained, and hardened so the same path fails when replayed.

## 2. Prerequisites

- C21-L16: Build provenance, SLSA and hardened CI/CD

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Reconstruct an attack path through CI/CD logs, registry metadata and signatures
2. Contain the compromise by revoking credentials and disabling the vulnerable trigger
3. Harden the pipeline so the attack path fails on replay
4. Write a security incident note for a CI/CD compromise

## 4. Conceptual explanation

### CI/CD attack vectors

| Vector | Description | OWASP ID |
|---|---|---|
| **Poisoned pipeline execution (direct)** | Attacker modifies workflow file in a PR and merges it to trigger execution | CICD-SEC-1 |
| **Poisoned pipeline execution (indirect)** | Attacker compromises a third-party action or dependency the workflow uses | CICD-SEC-3 |
| **Credential exposure in logs** | Secrets printed to CI logs (e.g., environment dump, debug mode) | CICD-SEC-6 |
| **Excessive token permissions** | Workflow GITHUB_TOKEN has write access to all repositories | CICD-SEC-9 |
| **Action tag hijacking** | Attacker takes control of a GitHub organisation and repoints action tags | CICD-SEC-3 |

### Reconstructing the attack

**Sources of evidence:**
- CI/CD run logs (what commands ran, in what order)
- Registry metadata (who pushed, when, from which runner IP)
- Git history (which commits triggered which runs)
- Signatures (which images are signed, by which identity)
- Audit logs (GitHub audit log: when was a secret accessed, what workflows ran)

**Investigation sequence:**
1. Find the unsigned image: `cosign verify` fails → no signature
2. Find the registry push: registry access log shows push from unknown runner IP
3. Trace the runner IP to a CI run: GitHub Actions run log at that timestamp
4. Identify the trigger: which commit or PR triggered the run
5. Identify the entry point: compromised action, modified workflow, or leaked credential

### Credential revocation order

```
1. REVOKE: immediately disable the compromised credential (registry token, cloud IAM key)
2. ROTATE: generate new credentials; update legitimate users
3. ASSESS: identify all systems that could have been accessed with the compromised credential
4. REMEDIATE: fix the pipeline misconfiguration that allowed the compromise
5. VERIFY: replay the attack; confirm it fails
```

**Note:** This is the same REVOKE → ROTATE → ASSESS order as C21-L04 (leaked credentials), applied to pipeline-level credentials.

### Identifying affected artefacts

```bash
# Which images were pushed between the compromise time and revocation?
# Use registry access logs + provenance verification

COMPROMISE_START="2026-11-24T02:00:00Z"
REVOCATION_TIME="2026-11-24T02:47:00Z"

# Check which images in the registry lack valid provenance
for IMAGE in $(oras discover localhost:5000 2>/dev/null | grep orders-api | awk '{print $1}'); do
  gh attestation verify oci://$IMAGE --repo brewbase/app 2>/dev/null || \
    echo "NO PROVENANCE: $IMAGE"
done
```

## 5. Architecture and working principles

```mermaid
sequenceDiagram
    participant ATK as Attacker
    participant GH as GitHub
    participant CI as GitHub Actions
    participant REG as Registry
    participant DEF as Defender

    ATK->>GH: Compromise action repo (org takeover)
    ATK->>GH: Repoint actions/setup-node@v4 → malicious SHA
    CI->>GH: PR workflow runs: uses actions/setup-node@v4
    GH->>CI: Returns malicious code
    CI->>CI: Malicious code dumps env → exfiltrates REGISTRY_TOKEN
    ATK->>REG: Push unsigned malicious image (using stolen REGISTRY_TOKEN)
    
    DEF->>REG: cosign verify → FAIL (no signature)
    DEF->>REG: registry logs → push from unknown IP at 02:30
    DEF->>GH: GitHub audit log → REGISTRY_TOKEN used from unknown runner
    DEF->>GH: CI run log → actions/setup-node exfiltrated credentials
    DEF->>GH: REVOKE REGISTRY_TOKEN
    DEF->>GH: Pin all actions to SHA
    DEF->>CI: Replay attack → FAIL (SHA does not point to malicious code)
```

## 6. Real-world engineering examples

**The compromised actions/reviewdog action (2021):** An attacker gained access to the `reviewdog` GitHub organisation and created a malicious tag. Repositories using `uses: reviewdog/action-setup@v1` ran the malicious code. The malicious code exfiltrated `GITHUB_TOKEN` and repository secrets. Post-incident: the action was patched within hours; teams that had pinned by SHA were unaffected.

**The XZ Utils supply chain attack parallel:** In 2024, a sophisticated attacker spent two years building trust in the XZ Utils project before inserting a backdoor. The parallel in CI/CD: a malicious contributor building trust in a popular GitHub Action before repointing a tag. SLSA provenance requirements reduce this risk by tying builds to verified source commits.

**The DEBUG mode that printed secrets:** A team enabled `ACTIONS_STEP_DEBUG=true` in their GitHub Actions secrets to debug a flaky test. This flag causes all step outputs to be logged, including environment variables. Their `AWS_SECRET_ACCESS_KEY` appeared in the run log. The log was public (open-source repository). Post-incident: debug flag removed; run logs reviewed for secrets before making a repository public.

## 7. Technical demonstration

```bash
# Setup: broken CI/CD environment (simulate a compromised pipeline)
bash labs/LAB17_pipeline_attack/setup_broken_state.sh

# This introduces:
# 1. An action used without SHA pinning that has been "compromised" (repointed)
# 2. A workflow with excessive permissions (GITHUB_TOKEN: write-all)
# 3. A registry token leaked in CI logs (DEBUG mode)
# 4. An unsigned image in the registry pushed from an unauthorized source

# --- Reconstruct the attack ---

# Step 1: Find unsigned images
echo "=== Images without valid signatures ==="
for IMAGE in $(docker images --format "{{.Repository}}:{{.Tag}}" | grep brewbase); do
  cosign verify --key cosign.pub "$IMAGE" 2>/dev/null || \
    echo "UNSIGNED/INVALID: $IMAGE"
done

# Step 2: Find when the unsigned image was pushed
docker inspect localhost:5000/brewbase-orders-api:latest | \
  jq '.[0].Metadata.LastTagTime'

# Step 3: Review CI run logs for that time window
# (In a real incident: GitHub audit log API or CI system logs)
grep -A 20 "REGISTRY_TOKEN" labs/LAB17_pipeline_attack/simulated_run_log.txt

# Step 4: Identify the entry point
grep "actions/" labs/LAB17_pipeline_attack/simulated_workflow.yml | \
  grep -v "@[0-9a-f]\{40\}"  # actions not pinned by SHA

# --- Contain the compromise ---

# REVOKE: revoke the exposed credential
echo "REVOKE: Disabling REGISTRY_TOKEN (manual step in real incident)"
# docker logout localhost:5000 (or invalidate token in Vault/cloud)

# Identify affected artefacts
echo "=== Artefacts pushed between compromise and revocation ==="
# Check registry for images pushed in the compromise window
# (In real registries: registry access logs or audit events)
docker inspect localhost:5000/brewbase-orders-api:latest | \
  jq '.[0].Metadata.LastTagTime'

# --- Harden the pipeline ---

# Fix 1: Pin the compromised action by SHA
grep -n "actions/setup-node" .github/workflows/release.yml
# → uses: actions/setup-node@v4  (INSECURE)

# Get current SHA
# (In real: `gh api /repos/actions/setup-node/git/refs/tags/v4 | jq -r '.object.sha'`)
# Replace tag with SHA:
sed -i 's|actions/setup-node@v4|actions/setup-node@39370e3970a6d050c480ffad463dd9b7d8f4f61  # v4.1.0|' \
  .github/workflows/release.yml

# Fix 2: Restrict GITHUB_TOKEN permissions
# Add to workflow:
cat >> .github/workflows/release.yml << 'EOF'
# Added: minimum permissions
permissions:
  contents: read
  packages: write
EOF

# Fix 3: Remove DEBUG flag
grep -n "ACTIONS_STEP_DEBUG" .github/workflows/release.yml
# Remove the debug flag

# --- Replay the attack ---
echo "=== Replaying attack with hardened pipeline ==="
bash labs/LAB17_pipeline_attack/replay_attack.sh
# → Expected: attack fails at the action SHA step (malicious code not executed)

# --- Write incident note ---
cat > INCIDENT_NOTE_L17.md << 'EOF'
# Incident Note: Pipeline Compromise — 2026-11-24

## Timeline
02:00: Attacker gained access to upstream action organisation
02:17: actions/setup-node@v4 tag repointed to malicious SHA
02:23: Brewbase CI workflow triggered (PR merge)
02:30: Malicious code executed; REGISTRY_TOKEN exfiltrated via environment dump
02:34: Unsigned malicious image pushed to registry
02:47: Security team detected unsigned image; investigation started
02:52: REGISTRY_TOKEN revoked

## Root cause
1. `actions/setup-node@v4` used without SHA pinning — attacker repointed the tag
2. `ACTIONS_STEP_DEBUG=true` in workflow environment — caused credential exposure in logs
3. No provenance verification before deploy — unsigned image would have deployed

## Affected artefacts
- brewbase-orders-api:latest (pushed 02:34) — do not deploy; replace with last verified image

## Fixes applied
1. All actions pinned by SHA
2. DEBUG mode removed
3. Minimum `permissions:` added to all workflows
4. Provenance verification added before deploy step

## Preventive controls
- OpenSSF Scorecard Pinned-Dependencies check in CI (would have detected missing SHA pins)
- SLSA L2 provenance verification before deploy (would have blocked unsigned image)
EOF
```

## 8. Hands-on lab

See [labs/LAB17_pipeline_attack/README.md](../labs/LAB17_pipeline_attack/README.md).

**Goal:** A local deliberately vulnerable CI/CD environment has been abused — an unsigned image appeared in the registry and a deploy credential was used from an unknown runner. Reconstruct the path using logs and registry metadata, contain it, harden the pipeline, and replay the attack to show it fails.

**Success criteria:**
- Attack path reconstructed with: entry point, credential exfiltration method, and push time
- Credential revoked; affected artefacts identified
- Pipeline hardened: SHA pins, minimum permissions, provenance gate
- Attack replay fails at the entry point; incident note written

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Hardening without replaying the attack | Cannot confirm the fix works | Always replay the original attack after hardening |
| Revoking credentials without rotating | Other systems using the same credential break | Rotate before revoking (or coordinate rotation with revocation) |
| Pinning only the entry-point action | Other unpinned actions remain exploitable | Pin ALL third-party actions by SHA |

## 10. Best practices

1. **Treat CI/CD credentials as production credentials** — the CI/CD system can push images and access cloud resources; it deserves the same security as the application.
2. **Verify provenance before deploy** — an image without valid provenance should not reach production, regardless of how it got into the registry.
3. **Replay the attack after hardening** — the fix is not confirmed until the attack fails; rerunning the attack scenario is the evidence.
4. **Keep CI/CD audit logs** — GitHub Actions, registry push logs, and secret access logs are the forensic record; ensure they are retained.
5. **Run Scorecard after any workflow change** — a score drop flags a new CICD risk introduced by the change.

## 11. Knowledge check

1. A "poisoned pipeline execution" attack using a third-party GitHub Action succeeds because:
   a) The attacker has write access to the target repository
   b) A workflow uses a third-party action by mutable tag, and the attacker repoints that tag to malicious code
   c) The attacker guesses the GITHUB_TOKEN value
   d) The workflow runs on a self-hosted runner that the attacker controls

2. The first step after detecting a compromised registry credential is to:
   a) Identify all artefacts that may have been affected
   b) Immediately revoke the credential to stop ongoing access
   c) Notify all users of the registry
   d) Rebuild the CI/CD pipeline from scratch

3. `ACTIONS_STEP_DEBUG=true` in a GitHub Actions workflow causes:
   a) The workflow to run in a sandboxed environment with no network access
   b) All step outputs, including environment variables, to be logged — potentially exposing secrets
   c) The workflow to run additional security checks
   d) GitHub to send an email notification for every step

4. After hardening a pipeline against a replay attack, you should:
   a) Run the original attack scenario and confirm it fails at the fixed entry point
   b) Delete the attack tools to prevent future use
   c) Notify all repository contributors of the attack
   d) Archive the compromised workflow and start a new one

**Answers:** 1-b, 2-b, 3-b, 4-a

## 12. Practical assignment

1. Using the GitHub Actions security hardening guide, audit a workflow and identify: (a) every action that uses a mutable tag, (b) any `pull_request_target` triggers, (c) any place where `ACTIONS_STEP_DEBUG` or equivalent might expose secrets. Write specific fixes for each finding.
2. Research the CI/CD Goat vulnerable lab environment. What are the five most critical vulnerable scenarios it provides? Which OWASP CI/CD Top 10 risks does each exercise?
3. Write a Semgrep rule that detects GitHub Actions `uses:` lines that reference a third-party action without a full 40-character commit SHA. The rule should match patterns like `uses: owner/repo@v2` or `uses: owner/repo@main` but not `uses: owner/repo@40charSHAhere`.

## 13. Lesson summary

CI/CD pipelines are attack surfaces with high-value targets: registry credentials, cloud IAM tokens, production secrets. Reconstruct attacks through CI logs, registry push logs, audit events and signature verification. Contain by revoking credentials immediately; identify affected artefacts. Harden by pinning actions by SHA, declaring minimum permissions, removing debug flags, and verifying provenance before deploy. Replay the attack to confirm the fix. OpenSSF Scorecard detects the most common CI/CD misconfigurations before they are exploited.

## 14. Further learning

- [OWASP Top 10 CI/CD Security Risks](https://owasp.org/www-project-top-10-ci-cd-security-risks/) — threat reference
- [GitHub Actions security hardening](https://docs.github.com/en/actions/security-guides/security-hardening-for-github-actions) — official guidance
- [CI/CD Goat](https://github.com/cider-security-research/cicd-goat) — vulnerable CI/CD practice environment
- [GitHub audit log](https://docs.github.com/en/organizations/keeping-your-organization-secure/managing-security-settings-for-your-organization/reviewing-the-audit-log-for-your-organization) — forensic source
- [OpenSSF Scorecard](https://github.com/ossf/scorecard) — automated security posture assessment
