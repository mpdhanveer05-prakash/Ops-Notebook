---
id: C21-L29
title: "Assembling the end-to-end DevSecOps pipeline"
course: C21
module: C21-M8
lesson_number: 29
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

The preceding 28 lessons each added one layer to Brewbase's security posture. This lesson assembles them into a single, coherent pipeline: from a developer's `git push` to a signed, scanned, policy-validated, running workload with runtime detection and compliance evidence. No layer is redundant; each addresses a gap the previous one leaves. By the end of this lesson you will be able to explain and demonstrate the entire DevSecOps pipeline for Brewbase end to end.

## 2. Prerequisites

All previous C21 lessons. This is the capstone of C21.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Map every security control in the C21 course to its position in the commit-to-cluster pipeline
2. Identify which controls are preventive, detective, or corrective
3. Demonstrate the complete pipeline end to end against a real or simulated attack
4. Design a minimal viable DevSecOps pipeline for a new project

## 4. Conceptual explanation

### The five pipeline stages and their controls

```
Stage 1: Code (git push)
  Controls:
  - Pre-commit hooks: Gitleaks (L04), Semgrep quick scan (L05)
  - Branch protection: required reviews, signed commits
  - Secret scanning: GitHub Advanced Security or Gitleaks CI job

Stage 2: Build (CI/CD pipeline)
  Controls:
  - SCA: Trivy (L09), Grype second engine (L09)
  - SAST: Semgrep (L05), SonarQube quality gate (L06)
  - Container build: multi-stage, distroless base (L11)
  - Container scan: Trivy --scanners vuln,config,secret (L11)
  - Dockerfile lint: Hadolint (L11)
  - IaC scan: Checkov + Trivy config (L12)
  - SBOM generation: Syft CycloneDX (L14)
  - Image signing: cosign keyless (L15)
  - Build provenance: GitHub artifact attestations SLSA L2 (L16)
  - OpenSSF Scorecard: pinned actions, min permissions (L16)

Stage 3: Publish (registry)
  Controls:
  - Digest pinning: images pushed by digest, not tag
  - Registry policy: only signed images accepted (Sigstore policy)
  - SBOM attached: OCI referrers (L14)
  - Attestation: cosign attest --type cyclonedx (L15)

Stage 4: Deploy (Kubernetes admission)
  Controls:
  - Helm values scan: Checkov + Kubescape (L12)
  - Conftest: OPA policies against Kubernetes manifests (L18)
  - Gatekeeper ConstraintTemplates: allowed registries, no-latest, no-privileged (L19)
  - Kyverno verifyImages: signed images only, mutateDigest (L20)
  - Pod Security Admission: restricted standard (L19)
  - Secrets delivery: ESO + OpenBao (L22, L23)
  - mTLS: SPIRE + Istio AuthorizationPolicy (L24)

Stage 5: Runtime (cluster)
  Controls:
  - Falco: runtime threat detection (L26)
  - kube-bench: CIS compliance scan (L27)
  - Kubescape: NSA/MITRE framework scan (L27)
  - Incident response: NIST SP 800-61 runbook (L28)
  - Audit log: OpenBao audit device (L22)
  - Compliance evidence: weekly pipeline (L27)
```

### Defence-in-depth mapping

| Attack | Preventive control | Detective control | Corrective control |
|---|---|---|---|
| Secret committed to Git | Gitleaks pre-commit (L04) | GitHub secret scanning | REVOKE → ROTATE runbook (L04) |
| Vulnerable dependency | Trivy/Grype SCA gate (L09) | Scheduled SCA scans | Dependency update PR |
| Misconfigured Dockerfile | Hadolint (L11) | Trivy config scan | Fix Dockerfile, rebuild |
| Hardcoded credential in image | Trivy secret scan (L11) | Registry scan | Revoke credential |
| Unsigned image deployed | Kyverno verifyImages (L20) | cosign verify | Block deployment, re-sign |
| IaC misconfiguration | Checkov gate (L12) | Trivy config post-deploy | Terraform fix |
| Over-privileged ServiceAccount | Admission policy (L18, L19) | RBAC audit (L24) | Update ClusterRole |
| Crypto-miner in container | Falco rule (L26) | Falco alert, Falcosidekick | IR runbook (L28) |
| Lateral movement | NetworkPolicy + mTLS (L24) | Falco network alert | IR containment |
| Credentials exfiltrated | Dynamic creds + short TTL (L22) | Vault audit log | Revoke lease, rotate |

### The minimal viable DevSecOps pipeline

For a new project with limited resources, implement these controls in order of impact-to-effort:

1. **Secret scanning** (Gitleaks, 30 min) — prevents the most common, most damaging mistake
2. **SCA** (Trivy, 1 hour) — catches known CVEs in dependencies automatically
3. **Image signing** (cosign, 2 hours) — provides end-to-end integrity from pipeline to cluster
4. **Admission control** (Kyverno verifyImages, 1 day) — enforces signed-images-only at the last gate
5. **Runtime detection** (Falco, 1 day) — detects actual attacks the previous controls missed
6. **Secrets management** (Vault/OpenBao, 2 days) — eliminates static credentials
7. **Compliance as code** (kube-bench, 2 hours) — provides audit evidence automatically

### Pipeline YAML: the complete Brewbase workflow

```yaml
# .github/workflows/devsecops.yml
name: DevSecOps pipeline
on:
  push:
    branches: [main]
  pull_request:

permissions:
  contents: read
  packages: write
  security-events: write
  id-token: write
  attestations: write

jobs:
  # Stage 1: Code quality and secret scanning
  code-quality:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683  # v4
        with:
          fetch-depth: 0

      - name: Secret scan
        uses: gitleaks/gitleaks-action@44c470fca2456f9611ccebc74d6c8ed9b48e13e8  # v2
        env:
          GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}

      - name: SAST scan
        run: |
          semgrep scan --config=auto --sarif \
            --output=semgrep-results.sarif .
        continue-on-error: true

      - name: Upload SAST results
        uses: github/codeql-action/upload-sarif@4dd16135b69a43b6c8efb853346f8437d92d3c93  # v3
        with:
          sarif_file: semgrep-results.sarif

  # Stage 2: Build and scan
  build-scan:
    needs: code-quality
    runs-on: ubuntu-latest
    outputs:
      image-digest: ${{ steps.build.outputs.digest }}
    steps:
      - uses: actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683

      - name: Set up Docker Buildx
        uses: docker/setup-buildx-action@c47758b77c9736f4b2ef4073d4d51994fabfe349  # v3

      - name: Log in to GHCR
        uses: docker/login-action@9780b0c442fbb1117ed29e0efdff1e18412f7567  # v3
        with:
          registry: ghcr.io
          username: ${{ github.actor }}
          password: ${{ secrets.GITHUB_TOKEN }}

      - name: Build image
        id: build
        uses: docker/build-push-action@48aba3b46d1b1fec4febb7c5d0eb3cedbbefcf73  # v6
        with:
          context: .
          push: true
          tags: ghcr.io/brewbase/orders-api:${{ github.sha }}
          cache-from: type=gha
          cache-to: type=gha,mode=max

      - name: SCA + vuln + config + secret scan
        uses: aquasecurity/trivy-action@18f2510ee396bbf400402947b394f2dd8c87dbb0  # v0.22
        with:
          image-ref: ghcr.io/brewbase/orders-api@${{ steps.build.outputs.digest }}
          format: sarif
          output: trivy-results.sarif
          scanners: vuln,config,secret
          exit-code: 1
          severity: CRITICAL,HIGH

      - name: Generate SBOM
        run: |
          syft ghcr.io/brewbase/orders-api@${{ steps.build.outputs.digest }} \
            -o cyclonedx-json > sbom.json

      - name: Sign image (keyless)
        uses: sigstore/cosign-installer@dc72c7d5c4d10cd6bcb8cf6e3fd625a9e5e537da  # v3
      - run: |
          cosign sign --yes \
            ghcr.io/brewbase/orders-api@${{ steps.build.outputs.digest }}

      - name: Attach SBOM
        run: |
          cosign attach sbom \
            --sbom sbom.json \
            --type cyclonedx \
            ghcr.io/brewbase/orders-api@${{ steps.build.outputs.digest }}

      - name: Generate build provenance attestation
        uses: actions/attest-build-provenance@ef244123ae31c0a84c7ee6a4ca86c5f21fcbff94  # v1
        with:
          subject-digest: ${{ steps.build.outputs.digest }}
          subject-name: ghcr.io/brewbase/orders-api
          push-to-registry: true

  # Stage 3: IaC scan
  iac-scan:
    needs: code-quality
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683

      - name: Checkov IaC scan
        uses: bridgecrewio/checkov-action@fd7c64ab2f9e8a37d8bda9abb4f8cecd3e7ce565  # v12
        with:
          directory: terraform/
          framework: terraform
          soft_fail: false
          output_format: sarif

      - name: Conftest Helm policy check
        run: |
          helm template brewbase charts/brewbase/ -f values.prod.yaml > rendered.yaml
          conftest test rendered.yaml -p policies/

  # Stage 4: Deploy (staging)
  deploy-staging:
    needs: [build-scan, iac-scan]
    runs-on: ubuntu-latest
    environment: staging
    steps:
      - name: Verify image signature before deploy
        run: |
          cosign verify \
            --certificate-identity "https://github.com/${{ github.repository }}/.github/workflows/devsecops.yml@refs/heads/main" \
            --certificate-oidc-issuer "https://token.actions.githubusercontent.com" \
            ghcr.io/brewbase/orders-api@${{ needs.build-scan.outputs.image-digest }}

      - name: Deploy to staging
        run: |
          kubectl set image deployment/orders-api \
            orders-api=ghcr.io/brewbase/orders-api@${{ needs.build-scan.outputs.image-digest }} \
            -n brewbase-staging
          kubectl rollout status deployment/orders-api -n brewbase-staging
```

## 5. Architecture and working principles

```mermaid
graph LR
    DEV[Developer\ngit push]
    
    subgraph "Stage 1: Code"
        GITL[Gitleaks\nsecret scan]
        SAST[Semgrep\nSAST]
    end

    subgraph "Stage 2: Build"
        BUILD[Docker build\ndistroless]
        TRIVY[Trivy\nvuln+config+secret]
        SBOM[Syft\nSBOM]
        SIGN[cosign\nkeyless sign]
        PROV[GitHub\nprovenance]
    end

    subgraph "Stage 3: Publish"
        REG[GHCR\nimage registry]
        VERIFY[cosign verify\npre-deploy]
    end

    subgraph "Stage 4: Admit"
        CONF[Conftest\nHelm policy]
        KYVER[Kyverno\nverifyImages]
        GATE[Gatekeeper\nconstraints]
        ESO[ESO\ndynamic secrets]
    end

    subgraph "Stage 5: Runtime"
        FALCO[Falco\nthreat detection]
        BENCH[kube-bench\ncompliance]
        IR[IR runbook\nNIST 800-61]
    end

    DEV --> GITL --> SAST --> BUILD --> TRIVY --> SBOM --> SIGN --> PROV --> REG
    REG --> VERIFY --> CONF --> KYVER --> GATE --> ESO
    ESO --> FALCO --> BENCH --> IR

    style SIGN fill:#1565c0,color:#fff
    style KYVER fill:#34a853,color:#fff
    style FALCO fill:#ea4335,color:#fff
```

## 6. Real-world engineering examples

**The pipeline that caught an attack mid-flight:** A supply-chain attack injected malicious code into a transitive dependency of Brewbase's Node.js application. The injected code called an external URL and exfiltrated environment variables. The Trivy SCA scan in Stage 2 detected the malicious package (it had a known CVE). The pipeline failed before the image was pushed to the registry. The malicious dependency never ran in production. Post-incident analysis: the attack would have been detected by Falco at runtime even if it had reached production — defence-in-depth working as designed.

**The team that skipped straight to runtime detection:** A startup team built a Kubernetes platform but had budget for only one security tool. They chose Falco. For 6 months, Falco caught runtime anomalies. But it also generated 50+ alerts per day from their own applications doing things Falco didn't recognise as normal. The team spent more time tuning Falco than on features. Post-retrospective: they added secret scanning and SCA gates (30-minute effort each), which caught issues before they reached the cluster, reducing Falco noise by 80%.

**The end-to-end verification that proved compliance:** A regulated financial services company (Brewbase's enterprise customer) asked for evidence that the application running in their cluster was exactly the code that passed security review. The team produced: (a) the git commit hash, (b) the SLSA provenance attestation linking the commit to the image digest, (c) the cosign signature proving the pipeline identity signed the image, (d) the SBOM showing all components. The customer's security team verified the chain in 15 minutes. No manual review required.

## 7. Technical demonstration

```bash
# Full end-to-end pipeline simulation for Brewbase orders-api

# --- Stage 1: Code scan ---
echo "=== Stage 1: Code ==="
gitleaks detect --source . --verbose 2>&1 | tail -5
semgrep scan --config=p/security-audit src/ --quiet

# --- Stage 2: Build ---
echo "=== Stage 2: Build ==="
docker build \
  --tag localhost:5000/brewbase-orders-api:$(git rev-parse --short HEAD) \
  --file Dockerfile \
  .

# Push to local registry
docker push localhost:5000/brewbase-orders-api:$(git rev-parse --short HEAD)

# Get digest
IMAGE_DIGEST=$(docker inspect --format='{{index .RepoDigests 0}}' \
  localhost:5000/brewbase-orders-api:$(git rev-parse --short HEAD) | cut -d@ -f2)

echo "Image digest: $IMAGE_DIGEST"

# Trivy scan: fail on CRITICAL/HIGH
trivy image \
  --scanners vuln,config,secret \
  --severity CRITICAL,HIGH \
  --exit-code 1 \
  "localhost:5000/brewbase-orders-api@$IMAGE_DIGEST"

# Generate SBOM
syft "localhost:5000/brewbase-orders-api@$IMAGE_DIGEST" \
  -o cyclonedx-json > sbom-$(date +%Y%m%d).json
echo "SBOM: $(jq '.components | length' sbom-$(date +%Y%m%d).json) components"

# Sign the image by digest
cosign sign --yes "localhost:5000/brewbase-orders-api@$IMAGE_DIGEST"

# Attach SBOM
cosign attach sbom \
  --sbom sbom-$(date +%Y%m%d).json \
  --type cyclonedx \
  "localhost:5000/brewbase-orders-api@$IMAGE_DIGEST"

echo "Image signed and SBOM attached"

# --- Stage 3: Verify before deploy ---
echo "=== Stage 3: Verify ==="
cosign verify \
  --key cosign.pub \
  "localhost:5000/brewbase-orders-api@$IMAGE_DIGEST" \
  2>&1 | grep "Verified OK"

# --- Stage 4: Deploy with admission control ---
echo "=== Stage 4: Admit ==="
# Conftest Helm policy check
helm template brewbase charts/brewbase/ -f values.prod.yaml | \
  conftest test - -p policies/
echo "Conftest: passed"

# Deploy (Kyverno will verify signature on admission)
kubectl set image deployment/orders-api \
  "orders-api=localhost:5000/brewbase-orders-api@$IMAGE_DIGEST" \
  -n brewbase-production

kubectl rollout status deployment/orders-api -n brewbase-production
echo "Deployed: $(kubectl get pods -n brewbase-production -l app=orders-api -o name | head -1)"

# --- Stage 5: Runtime ---
echo "=== Stage 5: Runtime ==="
# Confirm Falco is active
kubectl get pods -n falco -l app.kubernetes.io/name=falco

# Run compliance check
kubescape scan framework nsa \
  --include-namespaces brewbase-production \
  2>&1 | grep "Risk score"

# Run kube-bench summary
kubectl logs job/kube-bench 2>/dev/null | grep -E "Total PASS|Total FAIL|Total WARN" || \
  echo "Re-run kube-bench: kubectl apply -f kube-bench-job.yaml"

echo "=== Pipeline complete: commit → signed → verified → admitted → running ==="
echo "Image: localhost:5000/brewbase-orders-api@$IMAGE_DIGEST"
```

## 8. Hands-on lab

See [labs/LAB29_end_to_end_pipeline/README.md](../labs/LAB29_end_to_end_pipeline/README.md).

**Goal:** Run the complete Brewbase DevSecOps pipeline from a code change to a running, monitored workload. Inject one fault at each stage (a secret in code, a vulnerable dependency, an unsigned image, an over-privileged pod spec) and confirm that the appropriate control catches it.

**Success criteria:**
- All 5 pipeline stages complete without manual intervention
- Each injected fault caught by the correct control at the correct stage
- Final workload: signed image, SBOM attached, dynamic credentials from ESO, Falco monitoring active
- Pipeline output: SARIF reports uploaded, SBOM stored, provenance attestation verified

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Controls installed but not gated | Pipeline always passes | Every scan must have an `exit-code: 1` condition for failures |
| Security stages skipped on PRs | Attackers open PRs to bypass scanning | Apply all stages to `pull_request` trigger, not just `push` |
| Signing after push by tag | cosign signs the tag, not the digest | Always sign by digest; build outputs digest from `docker/build-push-action` |

## 10. Best practices

1. **Gate on every stage** — a scan that never fails the pipeline is a scan that provides no protection.
2. **Defence-in-depth** — no single control is perfect; each layer catches what the previous missed.
3. **Sign by digest** — tags are mutable; digests are immutable. Signing a tag is signing what the tag points to now, not what it will point to later.
4. **Start with the highest-impact, lowest-effort controls** — secret scanning and SCA take under an hour and prevent the most common breaches.
5. **Measure the pipeline's security posture** — track: scan pass rate, mean time to fix a critical CVE, number of Falco alerts per week, compliance scan score. Without measurement, improvement is guesswork.

## 11. Knowledge check

1. The DevSecOps principle of "shift security left" means:
   a) Automated security tests run only after code is deployed
   b) Security controls are applied as early as possible in the development lifecycle (pre-commit, CI/CD) rather than only at runtime
   c) The security team is responsible for security, not developers
   d) Security requirements are written after the feature is implemented

2. In a defence-in-depth DevSecOps pipeline, if a compromised dependency package reaches the production image:
   a) The pipeline has failed completely and all controls should be reviewed
   b) The runtime layer (Falco, network policies) can still detect and contain the attack even if the build-time SCA scan missed it
   c) The only remediation is a full cluster rebuild
   d) The admission control layer will reject the image because it contains a vulnerable dependency

3. The minimum viable DevSecOps pipeline should prioritise secret scanning and SCA over other controls because:
   a) They are cheaper to run than other tools
   b) They prevent the most common, highest-impact breaches (exposed credentials and known-CVE exploits) with minimal implementation effort
   c) They are required by all compliance frameworks
   d) They are the only controls that work without Kubernetes

4. Signing an image by digest rather than by tag ensures:
   a) The signature covers the entire image layer tree, including base layers
   b) The signature is immutably bound to the exact image content; no one can replace the image with different content and claim it was signed
   c) The image can only be pulled from the original registry
   d) The signature is automatically renewed when the image is rebuilt

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Draw the complete DevSecOps pipeline for a new Brewbase microservice (`payment-api`) from scratch. For each stage, list: (a) the tool, (b) the control it enforces, (c) the attack it prevents or detects, (d) the minimum viable implementation (copy-paste pipeline YAML or one-liner command). The drawing should show the pipeline as a CI/CD workflow with branch decisions (pass/fail per stage).
2. Measure the security coverage gap: take the OWASP Top 10 (2021) and the OWASP CI/CD Top 10 and map each item to a C21 control. Which items are covered by the Brewbase DevSecOps pipeline? Which are not covered (gaps)? For each gap, propose a control from the C21 tool suite or recommend an additional tool.
3. Conduct a tabletop exercise: given the following scenario — "An npm package published by a trusted author is compromised and a malicious version is published as a minor update (0.x.y+1). Brewbase's `package.json` has a `^0.x.y` range that accepts this update. The malicious code makes a network connection to an attacker-controlled server and exfiltrates the mounted Vault secret." — walk through which pipeline controls would and would not catch this attack at each stage, and propose one additional control that would close the gap.

## 13. Lesson summary

The end-to-end Brewbase DevSecOps pipeline implements 25+ security controls across five stages: Code (secret scanning, SAST), Build (SCA, container scan, SBOM, signing, provenance), Publish (digest-based signing, SBOM referrer), Deploy (admission control, secrets delivery, mTLS), and Runtime (Falco, compliance, incident response). No single control is complete; defence-in-depth ensures that an attack missed at one stage is caught at the next. The minimal viable pipeline starts with secret scanning and SCA; builds up to signing and admission control; adds runtime detection last. Measure the pipeline's effectiveness: coverage gaps, mean time to detect, mean time to fix, compliance scan score.

## 14. Further learning

- C22: Site Reliability Engineering — availability, SLOs, incident management for the same Brewbase platform
- [CNCF Security TAG whitepaper](https://github.com/cncf/tag-security/blob/main/security-whitepaper/CNCF_cloud-native-security-whitepaper-Nov2020.pdf) — cloud-native security model
- [OWASP DevSecOps Guideline](https://owasp.org/www-project-devsecops-guideline/) — comprehensive process guide
- [NIST SSDF](https://csrc.nist.gov/Projects/ssdf) — Secure Software Development Framework
- [SLSA framework](https://slsa.dev/) — supply chain security levels reference
