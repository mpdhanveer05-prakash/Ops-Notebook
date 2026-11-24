---
id: C20-L11
title: "Workload identity federation across clouds"
course: C20
module: C20-M4
lesson_number: 11
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

A pipeline that accesses AWS from GitHub Actions traditionally uses a long-lived IAM access key stored in a repository secret. That key is a liability: it does not expire, it can be leaked, and it must be rotated manually. Workload identity federation eliminates it entirely. The pipeline proves its identity with a short-lived OIDC token issued by GitHub, and AWS (or GCP, or Azure) exchanges that token for temporary credentials — no stored secrets anywhere. This lesson configures that exchange for two clouds and proves that a workflow from the wrong branch is correctly denied.

## 2. Prerequisites

- C20-L10: Federation fundamentals with OIDC and SAML
- C11-L19: GitHub Actions OIDC and secrets management

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain how a workload exchanges an OIDC token for short-lived credentials in AWS, Azure and Google Cloud
2. Configure a pipeline to obtain credentials in two clouds without any stored secret
3. Write trust conditions on `sub`, `aud` and repository claims that admit only the intended workload
4. Design cross-cloud workload access and evaluate SPIFFE-based alternatives

## 4. Conceptual explanation

### The long-lived key problem

| Problem | Detail |
|---|---|
| **No expiry** | An IAM access key never expires unless explicitly rotated; a leaked key remains valid indefinitely |
| **Rotation overhead** | Manual rotation requires coordination between the key holder and every service using it |
| **Blast radius** | A leaked key has the full permissions of the IAM user; there is no context limiting it to one pipeline |
| **Audit gap** | Long-lived keys appear in logs as the IAM user, not the specific pipeline that used them |

### How workload identity federation works

1. **Pipeline starts**: GitHub Actions runner mints a short-lived OIDC token (JWT) for the workflow. The token's claims describe the workflow: repository, branch, environment, workflow name, run ID.
2. **Token presented to cloud**: The pipeline calls the cloud's STS (AWS `AssumeRoleWithWebIdentity`, GCP `generateAccessToken`, Azure federated credential exchange) with the OIDC token.
3. **Cloud verifies the token**: The cloud downloads the IdP's JWKS, verifies the token signature, and checks the trust conditions configured in the IAM role, workload identity pool, or federated credential.
4. **Short-lived credentials returned**: If the conditions match, the cloud returns temporary credentials valid for the session (typically 1 hour).
5. **Credentials used and discarded**: The pipeline uses the credentials and they expire automatically — no cleanup required.

### AWS: IAM OIDC provider and AssumeRoleWithWebIdentity

```hcl
# Terraform: Create the OIDC provider for GitHub Actions
resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["d89e3bd43d5d909b47a18977aa9d5ce36cee184c"]
}

# IAM role with trust policy
resource "aws_iam_role" "github_actions" {
  name = "brewbase-ci-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          # CRITICAL: restrict to specific repo AND branch
          "token.actions.githubusercontent.com:sub" = "repo:brewbase/platform:ref:refs/heads/main"
        }
      }
    }]
  })
}
```

**The trust condition is the security boundary.** An overly broad condition is a critical vulnerability:

```hcl
# WRONG — admits any repo on GitHub to assume this role:
"token.actions.githubusercontent.com:sub" = "repo:*"

# CORRECT — only the specific repo on main:
"token.actions.githubusercontent.com:sub" = "repo:brewbase/platform:ref:refs/heads/main"
```

### Google Cloud: Workload identity pools and providers

```hcl
resource "google_iam_workload_identity_pool" "github" {
  workload_identity_pool_id = "github-actions"
  display_name              = "GitHub Actions"
}

resource "google_iam_workload_identity_pool_provider" "github" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github"
  
  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }

  # Map OIDC claims to Google attributes
  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
    "attribute.ref"        = "assertion.ref"
  }

  # Restrict to specific repository
  attribute_condition = "attribute.repository == 'brewbase/platform' && attribute.ref == 'refs/heads/main'"
}

# Bind a service account
resource "google_service_account_iam_binding" "workload_identity" {
  service_account_id = google_service_account.ci.name
  role               = "roles/iam.workloadIdentityUser"
  members = [
    "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/brewbase/platform"
  ]
}
```

### Azure: Federated identity credentials on managed identities

```bash
# Create a user-assigned managed identity
az identity create \
  --name brewbase-ci-identity \
  --resource-group brewbase-rg

# Add a federated credential
az identity federated-credential create \
  --identity-name brewbase-ci-identity \
  --resource-group brewbase-rg \
  --name github-main \
  --issuer https://token.actions.githubusercontent.com \
  --subject "repo:brewbase/platform:ref:refs/heads/main" \
  --audiences api://AzureADTokenExchange
```

### SPIFFE and SPIRE: provider-neutral workload identity

SPIFFE (Secure Production Identity Framework for Everyone) assigns each workload a cryptographic identity called a SPIFFE ID: `spiffe://trust-domain/path`. SPIRE is the reference implementation.

**When SPIFFE is better than cloud-specific workload identity:**
- Workloads in multiple clouds need to authenticate to each other (not to a cloud control plane)
- The workload runs on-premises and cloud-native OIDC federation is not available
- Zero-trust service-to-service authentication without cloud IAM

**Limitation:** SPIFFE/SPIRE adds operational complexity; for pipeline-to-cloud access, the cloud-native OIDC approach is simpler and sufficient.

## 5. Architecture and working principles

```mermaid
sequenceDiagram
    participant GH as GitHub Actions\n(workflow run)
    participant GH_OIDC as GitHub OIDC\n(token minter)
    participant AWS_STS as AWS STS
    participant GCP_STS as GCP STS

    GH->>GH_OIDC: Request OIDC token\n(audience=sts.amazonaws.com)
    GH_OIDC->>GH: JWT: sub=repo:brewbase/platform:ref:refs/heads/main

    GH->>AWS_STS: AssumeRoleWithWebIdentity\n(token + role ARN)
    AWS_STS->>AWS_STS: Download JWKS from GitHub\nVerify signature\nCheck sub condition
    AWS_STS->>GH: Temporary credentials\n(AccessKeyId, SecretAccessKey, SessionToken)\nExpiry: 1 hour

    GH->>GCP_STS: ExchangeToken\n(audience + subject token)
    GCP_STS->>GCP_STS: Verify OIDC token\nCheck attribute_condition
    GCP_STS->>GH: Short-lived access token

    Note over GH: Both credentials expire automatically
    Note over GH: No stored secrets anywhere
```

## 6. Real-world engineering examples

**The wildcard trust condition:** A startup configured AWS workload identity federation for their GitHub Actions pipelines. The IAM role trust policy had `"token.actions.githubusercontent.com:sub": "repo:brewbase/*"` — intended to allow all Brewbase repos. A security audit found that this condition admitted any repository under the `brewbase` GitHub organization, including forks by external contributors. If a contributor fork ran a workflow against their fork, it could have assumed the CI role and accessed production resources. Fix: use the exact repository name, not a wildcard.

**The pipeline that couldn't reach the second cloud:** A platform team configured GitHub Actions to access AWS with workload identity federation (working). They then tried to add GCP access. The GCP configuration was correct, but the pipeline kept getting `invalid_grant` errors from the GCP STS endpoint. Investigation: the audience claim in the GitHub OIDC token was `sts.amazonaws.com` (set for AWS). GCP requires the audience to be the workload identity provider's full URI. Fix: request two OIDC tokens in the same workflow, one per cloud, each with the correct audience.

**The SPIFFE mesh across clouds:** A platform company ran workloads in AWS and GCP that needed to authenticate to each other without storing credentials. They deployed SPIRE in each cloud and federated the two SPIRE trust domains. Each workload received a SPIFFE ID; mutual TLS between workloads used SVID (SPIFFE Verifiable Identity Document) certificates issued by SPIRE. When a workload moved from one cloud to another, its SPIFFE ID followed it. The alternative (each workload storing credentials for the other cloud) would have required managing credentials in both directions.

## 7. Technical demonstration

```yaml
# .github/workflows/deploy.yml
# Pipeline that accesses AWS AND GCP without any stored secrets

name: Deploy Brewbase
on:
  push:
    branches: [main]

permissions:
  id-token: write   # Required to request the OIDC token
  contents: read

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      # --- AWS access ---
      - name: Configure AWS credentials (OIDC)
        uses: aws-actions/configure-aws-credentials@v4
        with:
          role-to-assume: arn:aws:iam::123456789012:role/brewbase-ci-role
          role-session-name: github-actions-deploy
          aws-region: us-east-1

      - name: Verify AWS access
        run: aws s3 ls s3://brewbase-artifacts/

      # --- GCP access ---
      - name: Authenticate to Google Cloud (OIDC)
        uses: google-github-actions/auth@v2
        with:
          workload_identity_provider: projects/123456789/locations/global/workloadIdentityPools/github-actions/providers/github
          service_account: brewbase-ci@my-project.iam.gserviceaccount.com

      - name: Verify GCP access
        run: gcloud storage ls gs://brewbase-artifacts-gcp/

      # --- Negative test (run in a separate workflow from a different branch) ---
      # This workflow from "feature/my-branch" should FAIL at the credential step
      # because the trust condition requires main branch only
```

```bash
# Prove the trust conditions work
# 1. Confirm the main branch workflow succeeds (see above)

# 2. Run from a feature branch (should fail):
# In a fork or test branch, the sub will be:
# "repo:brewbase/platform:ref:refs/heads/feature/test"
# AWS will return: "An error occurred (AccessDenied): Not authorized to perform sts:AssumeRoleWithWebIdentity"
# GCP will return: "Request had invalid authentication credentials"

# 3. Inspect the OIDC token claims (from within a GitHub Actions run):
# Add this step to decode and display the token
- name: Inspect OIDC token
  run: |
    TOKEN=$(curl -H "Authorization: bearer $ACTIONS_ID_TOKEN_REQUEST_TOKEN" \
      "$ACTIONS_ID_TOKEN_REQUEST_URL&audience=sts.amazonaws.com" | jq -r .value)
    # Decode the payload (do not use the token for auth — this is for inspection only)
    echo "$TOKEN" | cut -d. -f2 | base64 -d 2>/dev/null | jq .
```

## 8. Hands-on lab

See [labs/LAB11_workload_identity/README.md](../labs/LAB11_workload_identity/README.md).

**Goal:** Configure a GitHub Actions workflow that lists objects in an AWS S3 bucket and a GCP Cloud Storage bucket using only OIDC federation. Trust conditions must restrict access to one repository and the `main` branch. Prove that a workflow from another branch is denied.

**Cost:** No charges expected. IAM roles, workload identity pools, and federated credentials are free. No compute or storage resources are created. Delete the IAM resources at the end and verify they are gone.

**Success criteria:**
- Main branch workflow accesses both clouds without stored credentials
- Feature branch workflow is denied at the credential step in both clouds
- Zero stored secrets in GitHub repository secrets (verify via Settings → Secrets → Actions)
- Trust condition documents are written explaining what each condition prevents

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Wildcard `sub` condition | Any repo in the org can assume the role | Use exact repo+branch: `repo:org/repo:ref:refs/heads/main` |
| Wrong audience for GCP | `invalid_grant` from GCP STS | GCP audience must be the workload identity provider URI, not `sts.amazonaws.com` |
| Missing `id-token: write` permission | "Unable to get OIDC token" | Add `permissions: id-token: write` to the job or workflow |
| `environment` claim mismatch | Deployment environment access denied | If using GitHub Environments, include the environment in the sub: `repo:org/repo:environment:production` |

## 10. Best practices

1. **Never use wildcards in workload identity trust conditions** — `repo:org/*` is a misconfiguration; use the exact repository name and, where possible, the exact branch.
2. **Use separate roles for each pipeline** — one CI role for staging, one for production; never share a production role with a staging pipeline.
3. **Set short session durations on assumed roles** — a 1-hour session duration is usually sufficient; a 12-hour session is a larger blast radius if the credentials are exposed.
4. **Test the negative case as part of CI** — a job that tests that a feature branch *cannot* assume the production role is as important as testing that main can.
5. **Audit IAM roles regularly for unused federated conditions** — old repositories or deleted branches in trust conditions create false access; review monthly.

## 11. Knowledge check

1. Workload identity federation eliminates long-lived credentials by:
   a) Encrypting stored credentials with a provider-managed key
   b) Using short-lived OIDC tokens issued by the CI system to exchange for temporary cloud credentials, with no secret ever stored
   c) Rotating stored credentials automatically every 24 hours
   d) Storing credentials in a vault that the pipeline accesses at runtime

2. The trust condition `"token.actions.githubusercontent.com:sub": "repo:brewbase/*"` is a security risk because:
   a) It allows workflows from any branch of the brewbase/platform repo
   b) It allows workflows from any repository in the brewbase organisation, including external contributor forks
   c) It does not restrict by audience claim, allowing any IdP to assume the role
   d) The wildcard `*` is not a valid value in AWS IAM conditions

3. When accessing both AWS and GCP from a single GitHub Actions workflow:
   a) One OIDC token with audience `sts.amazonaws.com` works for both clouds
   b) Two separate OIDC tokens must be requested, each with the correct audience for its target cloud
   c) The workflow must use stored credentials for GCP because GCP does not support GitHub OIDC
   d) The OIDC token must be stored as a workflow secret before being used

4. The main advantage of SPIFFE/SPIRE over cloud-native workload identity for service-to-service communication is:
   a) SPIFFE/SPIRE is cheaper than cloud-native IAM
   b) SPIFFE/SPIRE provides workload identity that works across clouds and on-premises without depending on any cloud provider's IAM
   c) SPIFFE/SPIRE tokens last longer than cloud-native temporary credentials
   d) SPIFFE/SPIRE integrates natively with GitHub Actions

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Extend the trust policy to allow the production environment: the role can be assumed from `main` for staging AND from `main` with the GitHub Environment `production` for production deployments. Write the full IAM trust policy with both conditions and explain why both are needed.
2. Research the SPIFFE SVID (SPIFFE Verifiable Identity Document) format. What does a SPIFFE ID look like, and what are the two SVID types (X.509 and JWT)? In what scenario would you choose each?
3. Implement the negative test: create a workflow file for a `feature/test` branch that attempts to assume the production IAM role and verifies it receives an `AccessDenied` error. This test should pass (exit 0) when the trust condition correctly rejects the feature branch.

## 13. Lesson summary

Workload identity federation replaces long-lived IAM keys with OIDC token exchange. The pipeline's CI system mints a short-lived JWT describing the workflow; the cloud's STS validates the token against trust conditions and returns temporary credentials. Trust conditions on `sub`, `aud`, and repository claims are the security boundary — a wildcard condition admits any workflow and must never be used. Each cloud requires its own token request (different audiences). Azure uses federated credentials on managed identities; AWS uses OIDC providers and `AssumeRoleWithWebIdentity`; GCP uses workload identity pools and providers. SPIFFE/SPIRE provides workload identity independent of any cloud provider, useful for cross-cloud service-to-service authentication.

## 14. Further learning

- [GitHub Actions OIDC documentation](https://docs.github.com/en/actions/security-for-github-actions/security-hardening-your-deployments/about-security-hardening-with-openid-connect) — OIDC token claims and usage
- [AWS: Creating an OIDC provider for GitHub](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_providers_create_oidc.html)
- [GCP: Workload Identity Federation](https://cloud.google.com/iam/docs/workload-identity-federation)
- [Azure: Workload identity federation for GitHub](https://learn.microsoft.com/en-us/azure/developer/github/connect-from-azure-openid-connect)
- [SPIFFE specification](https://spiffe.io/docs/latest/spiffe-about/spiffe-concepts/)
- [SPIRE documentation](https://spiffe.io/docs/latest/spire-about/spire-concepts/)
