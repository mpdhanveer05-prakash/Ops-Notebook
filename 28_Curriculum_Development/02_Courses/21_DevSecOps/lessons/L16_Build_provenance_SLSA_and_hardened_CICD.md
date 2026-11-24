---
id: C21-L16
title: "Build provenance, SLSA and a hardened CI/CD system"
course: C21
module: C21-M5
lesson_number: 16
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

A signed image proves "this image has not been modified." Build provenance proves "this image was built from this commit, by this workflow, using these inputs." SLSA (Supply-chain Levels for Software Artefacts) is a framework for the requirements that provenance must meet. This lesson generates verifiable build provenance for Brewbase, hardens the GitHub Actions workflow against OWASP CI/CD Top 10 risks, and runs OpenSSF Scorecard to identify remaining gaps.

## 2. Prerequisites

- C21-L15: Signing and verifying artefacts with Sigstore
- C11-L19: Pipeline security and OIDC

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain SLSA build track levels and what each protects against
2. Generate and verify build provenance for a Brewbase image
3. Harden workflows against OWASP CI/CD Top 10
4. Assess a repository with OpenSSF Scorecard

## 4. Conceptual explanation

### SLSA build track levels

SLSA v1.0 defines four build levels (L0–L3) for the build track:

| Level | Requirements | Threat addressed |
|---|---|---|
| **L0** | No provenance | Baseline; no guarantees |
| **L1** | Provenance exists (but may be forged) | Accidental modification; establishes a baseline |
| **L2** | Provenance signed by build service; source tracked | Build-service compromise |
| **L3** | Provenance from a hardened build service; build inputs are hermetic | Persistent compromise of the build environment |

**L2 is achievable by most teams** using hosted CI/CD (GitHub Actions, GitLab CI) with the SLSA GitHub Generator.

### Build provenance

Provenance is a signed statement about how an artefact was built. It answers:
- **Who built it?** The workflow identity (GitHub Actions run URL)
- **What was the input?** The source commit SHA
- **When was it built?** Timestamp of the build
- **How was it built?** The workflow definition that ran
- **What was the environment?** Runner configuration

**GitHub artifact attestations** (available from GitHub Actions) generate SLSA-conformant provenance automatically:

```yaml
- name: Generate SBOM and provenance
  uses: actions/attest-build-provenance@v1
  with:
    subject-name: ghcr.io/brewbase/orders-api
    subject-digest: ${{ steps.build.outputs.digest }}
```

### OWASP CI/CD Top 10 hardening

| Risk | OWASP ID | Fix |
|---|---|---|
| Insufficient OIDC token permissions | CICD-SEC-9 | `permissions: contents: read` minimum; `id-token: write` only where needed |
| Unpinned actions | CICD-SEC-3 | Pin all third-party actions by commit SHA |
| Pull request target poisoning | CICD-SEC-4 | Avoid `pull_request_target` with untrusted code access |
| Excessive workflow secrets | CICD-SEC-6 | Scope secrets to jobs, not workflows |
| Self-hosted runner isolation | CICD-SEC-7 | Ephemeral runners; no shared persistent runners |

**Pinning actions by commit SHA:**
```yaml
# INSECURE — tag can be moved to point to malicious code
uses: actions/checkout@v4

# SECURE — commit SHA is immutable
uses: actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683  # v4.2.2
```

**Workflow token permissions:**
```yaml
# SECURE — minimum permissions, explicitly declared
permissions:
  contents: read
  packages: write
  id-token: write  # required for keyless signing only

jobs:
  build:
    permissions:
      contents: read
      packages: write
```

### OpenSSF Scorecard

Scorecard is a tool that evaluates a repository's security posture across categories and assigns a score (0–10).

```bash
# Install scorecard
brew install scorecard

# Run against a repository
scorecard --repo=github.com/brewbase/app --show-details

# Key checks:
# - Branch-Protection: branch protection rules configured
# - Dangerous-Workflow: no dangerous workflow patterns (pull_request_target)
# - Dependency-Update-Tool: Renovate or Dependabot configured
# - Pinned-Dependencies: actions pinned by SHA
# - Token-Permissions: minimum GITHUB_TOKEN permissions
# - Vulnerabilities: known CVEs in the repository
```

## 5. Architecture and working principles

```mermaid
graph TD
    COMMIT[Git commit\nSHA-verified]
    WORKFLOW[GitHub Actions\nhardened workflow]
    BUILD[Build image\nby digest]
    ATTEST[GitHub artifact attestation\nor slsa-github-generator]
    PROV[Provenance\nin Sigstore transparency log]
    VERIFY[gh attestation verify\nor slsa-verifier]
    DEPLOY[Deploy to kind\nafter provenance check]

    COMMIT --> WORKFLOW --> BUILD --> ATTEST --> PROV
    PROV --> VERIFY --> DEPLOY

    style ATTEST fill:#1565c0,color:#fff
    style VERIFY fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The compromised dependency that provenance would have caught:** A widely-used GitHub Action (a dependency of a Brewbase workflow) was compromised via a tag repoint attack — `actions/setup-node@v4` was redirected to a malicious commit for 6 hours. Teams with pinned SHA references were not affected; teams using `@v4` ran malicious code. Post-incident: Dependabot/Renovate configured to monitor action SHAs; `scorecard` check for `Pinned-Dependencies` added to CI.

**The `pull_request_target` injection (XZ-equivalent):** A team configured a CI workflow with `pull_request_target` and `checkout` of the head commit. An external contributor submitted a PR that modified the workflow file and exfiltrated secrets from the CI environment. The misconfiguration is a known OWASP CI/CD Security Risk (CICD-SEC-4). Post-incident: `pull_request_target` workflows only run base branch code, not the PR head.

**The SLSA verification that caught a midnight build:** A team's production deployment required SLSA L2 provenance verification before admission. At 2:47 AM, an operator attempted to deploy an image that had been built manually on their laptop (no provenance). The verify step rejected it. The incident was logged. The operator had intended to "just test something" but would have deployed an untested, unscanned image to production. The provenance check was the only gate that caught it.

## 7. Technical demonstration

```yaml
# .github/workflows/release.yml — hardened release workflow
name: Release Brewbase

on:
  push:
    tags:
      - "v*"

# Minimum permissions at the workflow level
permissions:
  contents: read

jobs:
  build-and-sign:
    runs-on: ubuntu-latest
    permissions:
      contents: read
      packages: write
      id-token: write  # required for keyless signing and provenance
      attestations: write  # required for artifact attestations

    outputs:
      image-digest: ${{ steps.push.outputs.digest }}

    steps:
      # Pin actions by SHA (use latest actual SHA — this is illustrative)
      - name: Checkout
        uses: actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683  # v4.2.2
        with:
          fetch-depth: 0  # required for provenance source tracking

      - name: Set up Docker Buildx
        uses: docker/setup-buildx-action@c47758b77c9736f4b2ef4073d4d51994fabfe349  # v3.7.1

      - name: Log in to GHCR
        uses: docker/login-action@9780b0c442fbb1117ed29e0efdff1e18412f7567  # v3.3.0
        with:
          registry: ghcr.io
          username: ${{ github.actor }}
          password: ${{ secrets.GITHUB_TOKEN }}

      - name: Build and push
        id: push
        uses: docker/build-push-action@4f58ea79222b3b9dc2c8bbdd6debcef730109a75  # v6.9.0
        with:
          context: services/orders-api/
          push: true
          tags: ghcr.io/${{ github.repository_owner }}/orders-api:${{ github.ref_name }}

      - name: Generate SBOM
        uses: anchore/sbom-action@61119d458adab75f756bc0b9e4bde25725f86a7a  # v0.17.2
        with:
          image: ghcr.io/${{ github.repository_owner }}/orders-api@${{ steps.push.outputs.digest }}
          format: cyclonedx-json
          output-file: sbom.cyclonedx.json

      - name: Attest build provenance
        uses: actions/attest-build-provenance@ef244123eb79f2f7a7e75d99086184180e6d0018  # v1.4.4
        with:
          subject-name: ghcr.io/${{ github.repository_owner }}/orders-api
          subject-digest: ${{ steps.push.outputs.digest }}

      - name: Attest SBOM
        uses: actions/attest-sbom@cbfd0027ae731a62a9bc828aaef4b5f78376b96e  # v1.4.5
        with:
          subject-name: ghcr.io/${{ github.repository_owner }}/orders-api
          subject-digest: ${{ steps.push.outputs.digest }}
          sbom-path: sbom.cyclonedx.json

  verify:
    needs: build-and-sign
    runs-on: ubuntu-latest
    permissions:
      contents: read
    steps:
      - name: Verify provenance
        env:
          GH_TOKEN: ${{ github.token }}
        run: |
          gh attestation verify \
            oci://ghcr.io/${{ github.repository_owner }}/orders-api@${{ needs.build-and-sign.outputs.image-digest }} \
            --repo ${{ github.repository }}
```

```bash
# --- OpenSSF Scorecard ---
scorecard --repo=github.com/brewbase/app --show-details --output-format json | \
  jq '.checks[] | {name: .name, score: .score, reason: .reason}'

# Common findings and fixes:
# Pinned-Dependencies: 2/10 → Pin all actions to SHAs
# Token-Permissions: 4/10 → Add permissions: block to workflows
# Branch-Protection: 3/10 → Enable branch protection with required checks
# Signed-Releases: 0/10 → Add cosign signing to release workflow

# After fixes:
scorecard --repo=github.com/brewbase/app --show-details | grep -E "Score|Name"
# Expected improvement: overall 4/10 → 7/10
```

## 8. Hands-on lab

See [labs/LAB16_provenance/README.md](../labs/LAB16_provenance/README.md).

**Goal:** Fork the Brewbase release workflow to a public GitHub repository, reduce token permissions, pin all actions by SHA, generate provenance and SBOM attestations, and verify them locally before loading the image into kind. Run Scorecard before and after.

**Success criteria:**
- Release workflow uses minimum `permissions` block
- All third-party actions pinned by commit SHA
- Provenance attestation generated and verifiable with `gh attestation verify`
- SBOM attestation generated and retrievable
- Scorecard score improved; every change explained

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Using `actions/checkout@v4` without SHA pin | Mutable tag; CICD-SEC-3 risk | `actions/checkout@11bd71...` (SHA) with a comment showing the version |
| `pull_request_target` with head checkout | Arbitrary PR code runs with elevated permissions | Only use `pull_request_target` with base branch code; `pull_request` for head code |
| `permissions: write-all` | Over-privileged token; CICD-SEC-9 | Enumerate only needed permissions; default to `contents: read` |

## 10. Best practices

1. **Pin every action by commit SHA** — tags can be moved; SHAs are immutable. Use Dependabot to keep SHA pins current.
2. **Declare minimum permissions explicitly** — `permissions:` at workflow level defaults to `read-all` in well-configured repositories; always declare what you need.
3. **Avoid `pull_request_target` with untrusted code** — this workflow trigger runs in the base branch's context with elevated permissions; use `pull_request` for PR code.
4. **Run Scorecard on every significant workflow change** — a score drop flags a new CICD risk.
5. **Verify provenance before deploy** — `gh attestation verify` before `kubectl apply` or `helm upgrade` closes the gap between build and deploy.

## 11. Knowledge check

1. SLSA Level 2 requires that provenance be:
   a) Generated by the developer's local machine
   b) Signed by the build service (hosted CI/CD), making it harder to forge than unsigned provenance
   c) Verifiable by all public registries automatically
   d) Generated with a hardware security module (HSM)

2. Pinning a GitHub Action by commit SHA (e.g., `actions/checkout@11bd71...`) protects against:
   a) The action's code changing, since it pins to the exact commit
   b) CVEs in the action's dependencies
   c) The action running on a compromised runner
   d) Excessive GITHUB_TOKEN permissions in the action

3. `pull_request_target` is more dangerous than `pull_request` because:
   a) It runs faster and so has fewer security checks
   b) It runs in the context of the base branch with elevated permissions, meaning a PR can inject code that runs with write access
   c) It is deprecated and no longer maintained
   d) It does not support `actions/checkout`

4. OpenSSF Scorecard's "Pinned-Dependencies" check evaluates:
   a) Whether the application's npm/pip/go dependencies are pinned to exact versions
   b) Whether GitHub Actions used in workflows are pinned by commit SHA or use a mutable tag/branch reference
   c) Whether Terraform provider versions are pinned in `required_providers`
   d) Whether Docker base images are pinned by digest

**Answers:** 1-b, 2-a, 3-b, 4-b

## 12. Practical assignment

1. Audit an existing GitHub Actions workflow for OWASP CI/CD Top 10 risks. For each `uses:` line in the workflow, check whether it uses a mutable tag (e.g., `@v4`) or an immutable SHA. Write a table listing each action, its current reference, and the commit SHA it should be pinned to.
2. Research the difference between `actions/attest-build-provenance` (GitHub's built-in) and the SLSA community generator (`slsa-framework/slsa-github-generator`). What SLSA level does each achieve? Which would you recommend for Brewbase and why?
3. Run OpenSSF Scorecard against a public GitHub repository of your choice. For the three lowest-scoring checks, propose specific configuration changes that would improve the score. Write the actual workflow YAML or configuration change for each.

## 13. Lesson summary

SLSA defines four levels of build provenance requirements. L2 is achievable with hosted CI/CD using GitHub artifact attestations or the SLSA generator. Harden workflows against OWASP CI/CD Top 10: pin actions by SHA, declare minimum permissions, avoid `pull_request_target` with untrusted code. OpenSSF Scorecard measures the overall security posture of a repository and prioritises improvements. Verify provenance with `gh attestation verify` before deployment. Generating and verifying provenance closes the "who built this?" question that signatures alone cannot answer.

## 14. Further learning

- [SLSA framework](https://slsa.dev/) — supply-chain levels and requirements
- [GitHub artifact attestations](https://docs.github.com/en/actions/security-for-github-actions/using-artifact-attestations) — provenance generation
- [OpenSSF Scorecard](https://github.com/ossf/scorecard) — repository security assessment
- [OWASP Top 10 CI/CD Security Risks](https://owasp.org/www-project-top-10-ci-cd-security-risks/) — threat reference
- [Pinning GitHub Actions](https://docs.github.com/en/actions/security-guides/security-hardening-for-github-actions#using-third-party-actions) — GitHub guidance
