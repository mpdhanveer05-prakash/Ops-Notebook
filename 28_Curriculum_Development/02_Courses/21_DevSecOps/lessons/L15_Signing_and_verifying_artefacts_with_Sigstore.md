---
id: C21-L15
title: "Signing and verifying artefacts with Sigstore"
course: C21
module: C21-M5
lesson_number: 15
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

A container image in a registry could have been modified after it was built. Without a signature, there is no way to verify that the image in the registry is the same one the pipeline built, or that it was built by an authorised builder. Sigstore makes signing approachable: cosign handles both key-based signing for local registries and keyless signing from GitHub Actions. This lesson signs all Brewbase images, attaches SBOM attestations, and configures verification that rejects images signed by a different identity.

## 2. Prerequisites

- C21-L14: SBOMs that answer real questions

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Sign and verify Brewbase images with cosign using a key pair against a local registry
2. Explain keyless signing with Fulcio certificates, OIDC identities and the Rekor transparency log
3. Verify signatures with identity and issuer constraints
4. Attach and verify in-toto attestations such as an SBOM attestation

## 4. Conceptual explanation

### Why signatures

| Property | What it proves |
|---|---|
| **Integrity** | The image has not been modified since signing |
| **Authenticity** | The image was signed by a known key or identity |
| **Non-repudiation** | The signer cannot deny having signed it (Rekor log entry) |

**Docker Content Trust (DCT) and Notary v1** are deprecated. The replacements are:
- **Sigstore** (cosign) — the dominant open-source solution, by default used by GitHub Actions, Tekton, and others
- **Notation** (Notary Project v2) — standardised by CNCF; uses a pluggable signer model

This lesson uses Sigstore/cosign as the primary tool.

### Key-based signing

```bash
# Generate a key pair
cosign generate-key-pair

# This creates:
# cosign.key (private key — keep secret)
# cosign.pub (public key — distribute to verifiers)

# Sign an image (by digest — always sign by digest, not tag)
IMAGE_DIGEST=$(docker inspect --format='{{index .RepoDigests 0}}' \
  localhost:5000/brewbase-orders-api:latest | cut -d@ -f2)

cosign sign --key cosign.key \
  localhost:5000/brewbase-orders-api@${IMAGE_DIGEST}

# Verify
cosign verify --key cosign.pub \
  localhost:5000/brewbase-orders-api@${IMAGE_DIGEST}
```

**Always sign by digest, never by tag.** A tag can be overwritten; a digest is immutable. Signing by tag means verifying a potentially different image.

### Keyless signing

Keyless signing eliminates the need to manage long-lived private keys. It uses:

1. **OIDC identity**: the GitHub Actions workflow's OIDC token identifies the builder (workflow run, repository, ref)
2. **Fulcio**: a certificate authority that issues a short-lived certificate binding the OIDC identity to a signing key
3. **Rekor**: a tamper-evident transparency log that records every signature event

```bash
# From a GitHub Actions workflow (OIDC automatically available)
- name: Sign image (keyless)
  env:
    COSIGN_EXPERIMENTAL: "true"  # required for keyless in older cosign
  run: |
    cosign sign \
      --oidc-issuer=https://token.actions.githubusercontent.com \
      ghcr.io/${{ github.repository }}/orders-api@${{ env.IMAGE_DIGEST }}
```

**Keyless verification with identity constraints:**
```bash
# Verify that the image was signed by EXACTLY this workflow identity
cosign verify \
  --certificate-identity "https://github.com/brewbase/app/.github/workflows/release.yml@refs/heads/main" \
  --certificate-oidc-issuer "https://token.actions.githubusercontent.com" \
  ghcr.io/brewbase/orders-api@sha256:abc123...

# "Any valid signature" is insufficient — it allows any GitHub user's workflow to sign
# Always verify with --certificate-identity and --certificate-oidc-issuer
```

### In-toto attestations

An attestation is a signed statement about an artefact — not just "I signed this" but "I built this from this source, with these inputs, at this time." In-toto is the framework for attestations.

```bash
# Attach an SBOM as an attestation
cosign attest --key cosign.key \
  --predicate sbom.cyclonedx.json \
  --type cyclonedx \
  localhost:5000/brewbase-orders-api@${IMAGE_DIGEST}

# Verify the attestation
cosign verify-attestation \
  --key cosign.pub \
  --type cyclonedx \
  localhost:5000/brewbase-orders-api@${IMAGE_DIGEST} | \
  jq '.payload | @base64d | fromjson | .predicate.components | length'
```

### Rekor transparency log

Rekor records every Sigstore signing event. This provides non-repudiation: even if the private key is later lost or compromised, the historical signing record is immutable.

```bash
# Get the Rekor log entry for a signature
cosign verify --key cosign.pub \
  localhost:5000/brewbase-orders-api@${IMAGE_DIGEST} \
  --output-file=/tmp/verify-output.json

# The verify output contains the Rekor log entry with:
# - Log ID and index
# - Signing timestamp
# - Certificate (for keyless) or public key hash (for key-based)
```

## 5. Architecture and working principles

```mermaid
graph TD
    BUILD[CI pipeline\nbuild image]
    PUSH[Push to registry\nby digest]
    SIGN_KP[cosign sign\n--key cosign.key]
    SIGN_KL[cosign sign\nkeyless: OIDC → Fulcio → Rekor]
    SIG[Signature\nstored as OCI referrer]
    ATTEST[cosign attest\nSBOM attestation]
    VERIFY[cosign verify\n--certificate-identity\n--certificate-oidc-issuer]
    DEPLOY[Kyverno verifyImages\nat admission time]

    BUILD --> PUSH --> SIGN_KP
    BUILD --> PUSH --> SIGN_KL
    SIGN_KP --> SIG
    SIGN_KL --> SIG
    PUSH --> ATTEST --> SIG
    SIG --> VERIFY --> DEPLOY

    style SIGN_KL fill:#34a853,color:#fff
    style VERIFY fill:#1565c0,color:#fff
    style DEPLOY fill:#ea4335,color:#fff
```

## 6. Real-world engineering examples

**The compromised image that passed tag verification:** A team used `cosign verify` without `--certificate-identity` constraints — "any valid signature passes." An attacker who compromised a developer's GitHub account signed a malicious image with that account's keyless signature. The verify check passed because the attacker had a valid OIDC-issued certificate. Post-incident: `--certificate-identity` now constrains signatures to the release workflow's exact path; individual developer GitHub identities cannot sign release images.

**The 90-second breach window:** A team forgot to sign by digest and signed by tag instead: `cosign sign --key cosign.key registry/app:latest`. An attacker overwrote the `:latest` tag between the sign step and the deploy step (a 90-second window). The image deployed was unsigned but referenced by the signed tag. Post-incident: sign by digest only; Kyverno mutates tags to digests at admission.

**The SBOM attestation that proved compliance:** An enterprise customer required proof that their Brewbase deployment's images contained no GPL-3 licensed components. The team retrieved the SBOM attestation from the registry, filtered for GPL-3 components, and provided a signed statement to the customer's auditors in 5 minutes. The attestation was timestamped and recorded in Rekor, making it tamper-evident.

## 7. Technical demonstration

```bash
# Install cosign
brew install sigstore/tap/cosign

# Start a local OCI registry
docker run -d -p 5000:5000 --name registry registry:2

# --- Key-based signing ---
# Generate key pair
cosign generate-key-pair
# → cosign.key (private — NEVER commit this)
# → cosign.pub (public — safe to distribute)

# Build and push image
docker build -t localhost:5000/brewbase-orders-api:1.0.0 services/orders-api/
docker push localhost:5000/brewbase-orders-api:1.0.0

# Get digest
IMAGE_DIGEST=$(docker inspect --format='{{.RepoDigests}}' \
  localhost:5000/brewbase-orders-api:1.0.0 2>/dev/null | \
  grep -o 'sha256:[a-f0-9]*')

# Sign by digest (not by tag)
cosign sign --key cosign.key \
  --tlog-upload=false \
  localhost:5000/brewbase-orders-api@${IMAGE_DIGEST}

# Verify
cosign verify --key cosign.pub \
  --insecure-ignore-tlog \
  localhost:5000/brewbase-orders-api@${IMAGE_DIGEST}
# → Verification for localhost:5000/brewbase-orders-api@sha256:...: PASSED

# Verify FAILS for a different image (proves the check works)
OTHER_DIGEST="sha256:0000000000000000000000000000000000000000000000000000000000000000"
cosign verify --key cosign.pub \
  --insecure-ignore-tlog \
  localhost:5000/brewbase-orders-api@${OTHER_DIGEST} 2>&1 || true
# → Error: no matching signatures

# --- Attach SBOM attestation ---
# Generate SBOM first
syft localhost:5000/brewbase-orders-api@${IMAGE_DIGEST} \
  -o cyclonedx-json > sbom.cyclonedx.json

# Attach SBOM as attestation
cosign attest --key cosign.key \
  --tlog-upload=false \
  --predicate sbom.cyclonedx.json \
  --type cyclonedx \
  localhost:5000/brewbase-orders-api@${IMAGE_DIGEST}

# Verify and inspect the attestation
cosign verify-attestation --key cosign.pub \
  --insecure-ignore-tlog \
  --type cyclonedx \
  localhost:5000/brewbase-orders-api@${IMAGE_DIGEST} | \
  jq '.payload | @base64d | fromjson | .predicate.metadata'

# --- List all signatures and attestations ---
oras discover localhost:5000/brewbase-orders-api@${IMAGE_DIGEST}
```

## 8. Hands-on lab

See [labs/LAB15_signing/README.md](../labs/LAB15_signing/README.md).

**Goal:** Sign all Brewbase images with a cosign key pair in a local registry, attach SBOM attestations, and verify them. Optional extension: keyless signing from a GitHub Actions workflow on a free public repository.

**Success criteria:**
- All Brewbase images signed by digest with the cosign key pair
- SBOM attestation attached and verifiable
- Verification fails for an image signed by a different key
- Optional: keyless signing from GitHub Actions with identity-constrained verification

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Signing by tag instead of digest | Attacker can overwrite tag between sign and deploy | Always sign by digest: `cosign sign image@sha256:...` |
| Verifying without identity constraints | Any valid signature passes, including attacker's | Always use `--certificate-identity` and `--certificate-oidc-issuer` |
| Committing `cosign.key` to the repository | Private key exposed; all signatures untrusted | Store the key in a secret manager (Vault, GitHub Secrets); never commit it |

## 10. Best practices

1. **Sign by digest, never by tag** — tags are mutable; digests are not.
2. **Verify with identity constraints** — `--certificate-identity` restricts valid signers to the specific workflow path, not any GitHub user.
3. **Use keyless signing for CI/CD** — eliminates long-lived private key management; Fulcio binds the identity to the workflow.
4. **Store key-based signing keys in a secrets manager** — Vault, AWS KMS, or Azure Key Vault; never in the repository.
5. **Attach SBOMs as attestations** — a signed SBOM attestation provides tamper-evident proof of composition.

## 11. Knowledge check

1. Signing an image by tag (e.g., `cosign sign image:latest`) is a security risk because:
   a) Tags consume more storage than digests
   b) A tag can be overwritten after signing, so the signature no longer corresponds to the deployed image
   c) `cosign` does not support signing by tag
   d) Tags expire after 24 hours in most OCI registries

2. Keyless signing with Sigstore uses an OIDC token to:
   a) Authenticate to the OCI registry
   b) Obtain a short-lived certificate from Fulcio that binds the signer's identity (e.g., GitHub Actions workflow) to the signing key
   c) Replace the need for a Rekor transparency log
   d) Store the signature inside the image layers

3. When verifying a keyless signature, using `--certificate-identity` is important because:
   a) Without it, `cosign verify` runs slower
   b) Without it, any valid OIDC-signed certificate passes — including from any GitHub user, not just the authorised pipeline
   c) `--certificate-identity` is required by the cosign CLI and always mandatory
   d) It prevents Rekor from logging the verification event

4. An in-toto attestation differs from a plain signature in that:
   a) Attestations are stored separately from signatures in a different OCI layer
   b) An attestation is a signed statement about the artefact (e.g., "this SBOM was generated from this image") rather than just "I signed this"
   c) Attestations use a different key format than signatures
   d) Attestations verify the OCI manifest only; signatures verify the image contents

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Demonstrate the difference between signing by tag and signing by digest: sign an image by tag, then push a different image to the same tag. Show that `cosign verify` on the new tag returns "PASSED" even though the new image was not signed. Then redo the exercise signing by digest and show that the original signature does not apply to the new image.
2. Research the difference between Sigstore (cosign) and Notation (Notary Project v2). Both are CNCF-hosted projects for signing OCI artefacts. What are the key architectural differences? When would an organisation choose Notation over cosign?
3. Write a GitHub Actions workflow step that (a) signs the Brewbase orders-api image with keyless signing, (b) attaches the SBOM as an attestation, and (c) verifies both the signature and the attestation with identity constraints before the image is pushed to the production registry.

## 13. Lesson summary

Container image signing proves integrity and authenticity. Docker Content Trust and Notary v1 are deprecated; Sigstore (cosign) is the standard. Always sign by digest, never by tag. Key-based signing is simpler for local registries; keyless signing (Fulcio + Rekor) eliminates key management in CI/CD. Verify with `--certificate-identity` and `--certificate-oidc-issuer` constraints — "any valid signature" is not sufficient. Attach SBOMs as in-toto attestations for tamper-evident composition evidence. Rekor records every signing event for non-repudiation.

## 14. Further learning

- [Sigstore cosign](https://github.com/sigstore/cosign) — documentation and examples
- [Fulcio](https://github.com/sigstore/fulcio) — keyless certificate authority
- [Rekor](https://github.com/sigstore/rekor) — transparency log
- [Notation project](https://notaryproject.dev/) — CNCF alternative to cosign
- [in-toto attestations](https://in-toto.io/) — attestation framework
