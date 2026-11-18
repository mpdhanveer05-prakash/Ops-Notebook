---
id: C11-L19
course: C11
module: C11-M4
title: Pipeline secrets and OIDC workload identity
level: intermediate
type: hands-on
estimated_minutes: 180
prerequisites: [C11-L02, C11-L06]
environment: local-containers
cost: "Free (OpenBao in a local container)."
tools: ["GitHub Actions", "OpenBao (local container)", "Docker Compose", "git, bash", "jq"]
diagrams: []
labs: [C11-LAB19]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Pipeline secrets and OIDC workload identity

## 1. Lesson introduction

A developer notices something odd in a recently published debug-log artifact: the registry token the pipeline uses to push images is printed in plain text. When they look for the secret in the repository settings it is still there, but so is the leaked value. Meanwhile, the team has started migrating to OIDC-based authentication to remove the static credential, and the new job fails with "permission denied" before it has pushed anything.

You are going to do two things in this lesson: understand how the token leaked and how to prevent that class of leak, and then fix the broken OIDC job. Both tasks require understanding what types of secrets pipelines carry, where and how they are stored, and how OIDC workload identity federation replaces a long-lived credential with a short-lived token that is bound to a specific repository, branch and environment.

**The problem this lesson solves:** knowing where secrets live, how they escape, how to rotate them without downtime, and how to replace them with OIDC so there is nothing to rotate.

## 2. Prerequisites

- C11-L02: GitHub Actions workflow syntax, jobs, steps, secrets and contexts; the `secrets` context.
- C11-L06: Nexus as a container registry; registry push credentials.
- JSON Web Tokens at a conceptual level (a signed JSON payload with header, claims and signature) are explained here; no prior JWT experience required.
- Basic curl and jq for inspecting HTTP responses in the lab.

**Self-check:**

1. What does "masking" a secret in a CI log mean? (The CI tool replaces occurrences of the secret value in the log output with `***`; it does not prevent the value being written to files, artifacts or environment variables.)
2. What is a service account key, and what is its main risk? (A long-lived credential that grants access to a service; if leaked it remains valid until manually rotated, often for months or years.)
3. What is OpenBao? (An open-source, community-maintained fork of HashiCorp Vault, with the same API, used here as a local secrets manager to demonstrate OIDC JWT authentication without a cloud account.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Classify pipeline secrets and explain how they leak (logs, artifacts, forks, caches, process lists, debug output).
2. Store and scope secrets in each CI tool and rotate them without downtime.
3. Explain the OIDC token exchange (issuer, subject, audience and custom claims) and write trust conditions that bind a token to a repository, branch and environment.
4. Replace a static credential with OIDC federation to a local OpenBao server, with an optional AWS IAM variant.

## 4. Conceptual explanation

### 4.1 Secret types and blast radius

| Secret type | Examples | Blast radius if leaked |
|---|---|---|
| Registry token | Docker Hub PAT, ECR token, Nexus deploy token | Write to every image in the registry |
| Deploy key | SSH key with repository write access | Push commits to the repository |
| Cloud static key | AWS access key, GCP service account JSON, Azure client secret | All resources the identity can access |
| Signing key | GPG key, Cosign key pair | Sign arbitrary artefacts as the project |
| Webhook secret | GitHub webhook HMAC secret | Forge webhook payloads |
| Database credential | Connection string with password | Read or write the database |

Blast radius determines priority for rotation after a suspected leak. A cloud key with broad IAM permissions is more dangerous than a webhook secret. The first action after detecting a leak is always to revoke the credential, not to understand how it leaked.

### 4.2 How secrets leak

| Leak path | Mechanism | Prevention |
|---|---|---|
| Log output | `echo $SECRET`, `set -x`, tool verbose mode | Never echo secrets; audit `set -x` in scripts; check tool debug flags |
| Artifact | Secret written to a file, file published as artifact | Scrub output files before publishing; do not publish raw logs as artifacts |
| Environment variable | `printenv` or `/proc/<pid>/environ` in a shared runner | Ephemeral runners; mask secrets; do not set secrets as environment variables unnecessarily |
| Cache | Secret written to a dependency cache (e.g., `.npmrc` with auth token) | Invalidate cache when rotating; never write auth tokens to cached directories |
| Fork pull request | Workflow triggered by fork accesses repository secrets | GitHub does not pass secrets to fork PR workflows on public repos; check other CI tools explicitly |
| Debug mode | `ACTIONS_RUNNER_DEBUG=true` publishes a debug log artifact with all environment variables | Never enable debug mode on production pipelines; restrict who can set it |
| Process list | `ps aux` on a shared machine shows command-line arguments | Pass secrets via environment variables, not command-line arguments |
| Transformed value | The masker replaces exact matches; `base64` or `url-encode` of a secret is not masked | Do not transform secrets before using them; if unavoidable, add the transformed value as a separate masked secret |

**Masking limits.** GitHub Actions masks the exact secret value. If a step computes `base64(SECRET)`, the base64 string is not masked. If a secret is a JSON object and a step prints a field, only the whole JSON string is masked. Some tools split secrets across log lines; each fragment may not match the mask pattern. Masking is a last-resort defence, not a primary control.

### 4.3 Storing secrets per CI tool

**GitHub Actions.** Repository secrets (Settings > Secrets and variables > Actions) and environment secrets (Settings > Environments > Secrets). Encrypted at rest; not shown after creation; accessible as `${{ secrets.NAME }}`. Fine-grained PATs with minimal scopes are preferred over classic PATs. Organisation secrets can be pinned to selected repositories.

**GitLab CI.** Project variables (Settings > CI/CD > Variables). Two attributes matter: **masked** (redacted in job logs) and **protected** (available only on protected branches and tags). A variable that is not protected is available on feature branches and fork pipelines. Masked variables must not contain characters that break the masking regex; check the GitLab UI's validation message. For structured secrets (JSON) use a base64-encoded variable and decode in the job, adding both values as masked variables.

**Jenkins.** Credentials store (Manage Jenkins > Credentials). Credential types include username/password, secret text, SSH private key and certificate. Use `withCredentials([string(credentialsId: 'my-cred', variable: 'MY_SECRET')])` to inject; the variable is unset after the block. Pipeline shared libraries can restrict which pipelines use which credentials.

**Azure Pipelines.** Secret pipeline variables (marked secret in the UI or YAML `issecret: true`) are masked and not passed to child processes unless mapped with `env:`. **Variable groups** backed by Azure Key Vault (C18 covers Key Vault in depth) link each variable to a Key Vault secret; rotating in Key Vault propagates to the pipeline on next run without editing the pipeline. Secret variables are not available to fork pull request builds.

**Bitbucket Pipelines.** Secured variables in Repository settings > Repository variables. Masked in logs; available to all pipelines in the repository. Deployment variables are scoped to a named deployment environment.

### 4.4 OIDC workload identity: the token exchange

**Problem with static credentials:** a long-lived key stored as a CI secret can be leaked, and its expiry is months or years away. The team must rotate it, store the new value, and hope no job fails during the rotation window.

**OIDC solution:** the CI platform is an **OpenID Connect (OIDC) issuer**. For each job, it mints a short-lived signed **JWT** (the OIDC token) containing claims about the job: repository, branch, environment, workflow name, run ID. The external service (OpenBao, AWS IAM, Azure AD, GCP Workload Identity) is configured to trust tokens from the issuer and exchange them for short-lived credentials when the token's claims match a **trust policy** (also called a trust condition or role binding).

**JWT anatomy:**

```
Header:  { "alg": "RS256", "typ": "JWT", "kid": "<key-id>" }
Payload: {
  "iss": "https://token.actions.githubusercontent.com",
  "sub": "repo:<org>/brewbase:environment:production",
  "aud": "https://openbao.internal",
  "ref": "refs/heads/main",
  "repository": "<org>/brewbase",
  "repository_owner": "<org>",
  "job_workflow_ref": "<org>/brewbase/.github/workflows/deploy.yml@refs/heads/main",
  "environment": "production",
  "exp": <now + 300>,
  "iat": <now>
}
Signature: RSA-SHA256(base64(header)+"."+base64(payload), <issuer-private-key>)
```

The **issuer** (`iss`) identifies the OIDC provider. The **subject** (`sub`) encodes the context; its format varies by event type (pull_request, push, environment). The **audience** (`aud`) is the external service's identifier; set it explicitly to prevent one service's token being replayed against another. **Custom claims** (`environment`, `ref`, `repository`) are what the trust policy matches.

**Subject formats in GitHub Actions:**

| Event | Subject (`sub`) format |
|---|---|
| `push` to branch | `repo:<org>/<repo>:ref:refs/heads/<branch>` |
| `push` to tag | `repo:<org>/<repo>:ref:refs/tags/<tag>` |
| `environment` deployment | `repo:<org>/<repo>:environment:<env-name>` |
| `pull_request` | `repo:<org>/<repo>:pull_request` |

An environment deployment job uses the environment form; a push-triggered job uses the ref form.

### 4.5 Writing trust conditions

A trust policy (OpenBao JWT role, AWS IAM trust policy, Azure federated credential) defines which JWT claims are required for an exchange to succeed.

**OpenBao JWT role (avoid wildcards):**

```json
{
  "role_type": "jwt",
  "bound_issuer": "https://token.actions.githubusercontent.com",
  "bound_audiences": ["https://openbao.internal"],
  "bound_claims": {
    "sub": "repo:myorg/brewbase:environment:production",
    "ref": "refs/heads/main"
  },
  "token_policies": ["brewbase-production-deploy"],
  "token_ttl": "5m",
  "token_max_ttl": "10m"
}
```

**Common mistakes in trust conditions:**

| Mistake | Risk | Fix |
|---|---|---|
| Wildcard `sub`: `"repo:myorg/*"` | Any repository in the org can obtain the credential | Bind to the exact repository and environment |
| No `aud` claim check | A token minted for another service can be replayed here | Always set `bound_audiences` and pass a matching `--audience` in the job |
| No branch check | A feature branch can deploy to production | Add `"ref": "refs/heads/main"` to `bound_claims` |
| Token TTL too long | A leaked token is valid for hours | Set `token_ttl` to 5 minutes; enough for one deploy |

**AWS IAM trust policy equivalent:**

```json
{
  "Effect": "Allow",
  "Principal": { "Federated": "arn:aws:iam::<account>:oidc-provider/token.actions.githubusercontent.com" },
  "Action": "sts:AssumeRoleWithWebIdentity",
  "Condition": {
    "StringEquals": {
      "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
      "token.actions.githubusercontent.com:sub": "repo:myorg/brewbase:environment:production"
    }
  }
}
```

### 4.6 GitLab id_tokens

GitLab CI provides OIDC tokens via the `id_tokens` keyword in the job:

```yaml
deploy:
  id_tokens:
    VAULT_TOKEN:
      aud: https://openbao.internal
  script:
    - vault login -method=jwt -path=jwt token=$VAULT_TOKEN
```

The audience must match the OpenBao role's `bound_audiences`. GitLab's issuer is the GitLab instance URL.

### Key terms

| Term | Definition |
|---|---|
| OIDC (OpenID Connect) | An identity layer on OAuth 2.0; used here for workload authentication via signed JWTs |
| JWT (JSON Web Token) | A signed, URL-safe JSON payload carrying identity claims; short-lived in OIDC exchanges |
| issuer (`iss`) | The entity that signed the JWT; the trust policy verifies this matches the expected CI provider |
| subject (`sub`) | The principal the JWT represents; encodes repository, branch or environment |
| audience (`aud`) | The intended recipient of the JWT; prevents token replay across services |
| trust policy | A rule on the external service (OpenBao role, IAM policy) that defines which claims are required |
| OpenBao | An open-source fork of HashiCorp Vault; provides secrets management and JWT auth compatible with Vault's API |
| workload identity | The identity of a compute workload (a CI job) rather than a human; removes the need for a human-managed static key |

## 5. Architecture and working principles

```mermaid
%% C11-D10 OIDC token exchange from pipeline to secrets store or cloud
sequenceDiagram
    participant Job as CI job (GitHub Actions)
    participant GH as GitHub OIDC endpoint
    participant BAO as OpenBao
    participant REG as Container registry

    Job->>GH: Request OIDC token (audience=https://openbao.internal)
    GH-->>Job: Signed JWT (sub=repo:org/repo:environment:production, exp=+5min)
    Job->>BAO: POST /v1/auth/jwt/login {role="deploy", jwt=<token>}
    BAO->>BAO: Verify signature, check bound_issuer, bound_audiences, bound_claims
    BAO-->>Job: Short-lived Vault token (TTL=5min, policy=brewbase-deploy)
    Job->>BAO: GET /v1/secret/data/registry/token
    BAO-->>Job: { registry_token: "eyJ..." }
    Job->>REG: docker login -u token -p eyJ... nexus.local:5000
    Job->>REG: docker push nexus.local:5000/brewbase/orders-api@sha256:abc
    REG-->>Job: Pushed
```

## 6. Real-world engineering examples

**The debug log artifact.** A team enabled `ACTIONS_RUNNER_DEBUG=true` to debug a flaky test. GitHub Actions publishes a debug log artifact containing every environment variable. The registry token appeared in plain text. The team revoked the token, regenerated it and added a check: `if: ${{ !contains(github.actor, 'debug') }}` on the artifact publish step, and banned `ACTIONS_RUNNER_DEBUG` from production pipelines via a required template.

**Rotation without downtime.** A team rotated a Nexus deploy token without a downtime by: creating the new token in Nexus, updating the secret in GitHub Settings, triggering a no-op workflow run to verify the new token works, and then revoking the old token. The old token remained valid during the validation window; the new secret was live in GitHub before the old token was revoked.

**OpenBao replacing static keys.** A logistics company replaced 47 static cloud keys stored as CI secrets with OIDC federation to OpenBao. Each role's `bound_claims` binds the exchange to a specific repository, environment and branch. The security team can audit all active roles in one place and revoke a role without touching any pipeline YAML.

## 7. Technical demonstration

**Lab starting point: the broken setup.**

The lab repository includes:
- A workflow with a static Nexus token (`NEXUS_TOKEN`) that appears in a debug log artifact.
- A second workflow job using OIDC that fails with `permission denied` from OpenBao.

**Step 1: Find the leak.**

```bash
# Download and inspect the debug artifact
gh run download <run-id> --name debug-logs --dir /tmp/debug
grep -r "NEXUS_TOKEN" /tmp/debug/
# Expected: NEXUS_TOKEN=supersecrettoken123
```

**Step 2: Revoke and remove the static secret.**

```bash
# Revoke in Nexus
curl -u admin:admin -X DELETE http://localhost:8081/service/rest/v1/security/users/ci-deploy/tokens/<token-id>
# Remove from GitHub repository secrets via gh CLI
gh secret delete NEXUS_TOKEN
```

**Step 3: Run OpenBao locally.**

```bash
docker run -d --name openbao -p 8200:8200 \
  -e VAULT_DEV_ROOT_TOKEN_ID=root \
  ghcr.io/openbao/openbao:2 server -dev
export VAULT_ADDR=http://localhost:8200
export VAULT_TOKEN=root
```

**Step 4: Configure OpenBao JWT auth.**

```bash
bao auth enable jwt
bao write auth/jwt/config \
  oidc_discovery_url="https://token.actions.githubusercontent.com" \
  bound_issuer="https://token.actions.githubusercontent.com"

# Create the registry secret
bao kv put secret/registry/nexus token="newregistrytoken456"

# Create the policy
bao policy write brewbase-deploy - <<'EOF'
path "secret/data/registry/nexus" { capabilities = ["read"] }
EOF

# Create the role (fix: add the correct sub and aud)
bao write auth/jwt/role/deploy \
  role_type=jwt \
  bound_audiences="https://openbao.internal" \
  bound_claims_type=glob \
  bound_claims='{"sub":"repo:myorg/brewbase:environment:production","ref":"refs/heads/main"}' \
  user_claim=sub \
  policies=brewbase-deploy \
  token_ttl=5m
```

**Step 5: Fix the workflow.**

The broken job has wrong audience and subject. Fixed version:

```yaml
jobs:
  deploy:
    runs-on: ubuntu-latest
    permissions:
      id-token: write
      contents: read
    environment: production
    steps:
      - name: Get OIDC token and fetch registry credential
        run: |
          # Request OIDC token with the correct audience
          OIDC_TOKEN=$(curl -sH "Authorization: bearer $ACTIONS_ID_TOKEN_REQUEST_TOKEN" \
            "$ACTIONS_ID_TOKEN_REQUEST_URL&audience=https://openbao.internal" | jq -r .value)

          # Exchange for a Vault token
          VAULT_TOKEN=$(curl -sf -X POST http://openbao.internal:8200/v1/auth/jwt/login \
            -d "{\"role\":\"deploy\",\"jwt\":\"$OIDC_TOKEN\"}" | jq -r .auth.client_token)

          # Fetch the registry token
          NEXUS_TOKEN=$(curl -sf -H "X-Vault-Token: $VAULT_TOKEN" \
            http://openbao.internal:8200/v1/secret/data/registry/nexus | jq -r .data.data.token)
          echo "::add-mask::$NEXUS_TOKEN"

          docker login nexus.local:5000 -u token --password-stdin <<< "$NEXUS_TOKEN"
```

**Expected output on success:**

```
Login Succeeded
Pushing nexus.local:5000/brewbase/orders-api@sha256:abc123...
```

**Expected output with wrong audience (the original bug):**

```
Error making API request: Code: 400. Errors: * missing audience claim
```

**Expected output with wrong subject (the other bug):**

```
Error making API request: Code: 403. Errors: * claim "sub" does not match
```

## 8. Hands-on lab

**C11-LAB19: Remove the static key, fix the trust**

Full instructions: `labs/LAB19_Remove_The_Static_Key_Fix_The_Trust/README.md`

**Overview.** You start from a repository with two pipeline problems: a static Nexus token that appears in a debug log artifact, and an OIDC job that fails with `permission denied`. You find the leak path, revoke and remove the static secret, start OpenBao locally, configure the JWT auth method, write the trust policy, and fix the workflow's audience and subject to match the OpenBao role. As a stretch goal, demonstrate that a workflow run from a feature branch is refused by the trust policy's branch claim.

**Tier:** local-containers. **Cost:** Free (OpenBao in a local container).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `missing audience claim` from OpenBao | The job requests an OIDC token without specifying an audience, so GitHub issues a default audience that does not match | Pass `audience=<your-audience>` in the token request URL; set the same value in `bound_audiences` |
| `claim "sub" does not match` | The subject in the JWT uses the environment form but the role binds to the ref form, or vice versa | Check which event triggers the workflow; environment deployment jobs use `repo:<org>/<repo>:environment:<env>` |
| `permissions: id-token: write` missing | The job cannot request an OIDC token without this permission | Add `permissions: id-token: write` at the job or workflow level |
| Secret appears in a debug artifact | `ACTIONS_RUNNER_DEBUG=true` was set at the repository or organisation level | Remove the setting; for temporary debugging, use `act` locally instead |
| Masked secret still visible in log | The secret was base64-encoded or transformed before logging | Add the transformed value as a separate masked secret |
| OpenBao returns 403 on a feature branch | `bound_claims` includes `"ref":"refs/heads/main"` | Expected: the trust policy is working. Use a different role for feature-branch deployments with a narrower policy |
| Rotation causes a failed run | The old secret was revoked before the new one was set in the CI tool | Update the CI secret first, verify with a test run, then revoke the old credential |

## 10. Best practices

1. **Classify before storing.** Know the blast radius of each secret before choosing where to store it. Cloud keys go in a secrets manager (C21), not in CI environment variables.
2. **Prefer OIDC over static keys.** A key that does not exist cannot be leaked. For every cloud provider and OpenBao/Vault integration, OIDC is available.
3. **Never echo secrets.** Add a linter step (e.g., `truffleHog`, `gitleaks`) to the CI pipeline. C11-L26 covers scanning in depth.
4. **Narrow trust conditions.** A role that trusts `repo:myorg/*` grants every repository. Trust the exact repository, branch and environment.
5. **Set a short token TTL.** 5 minutes is enough for one deployment step. A leaked short-lived token expires before an attacker can act.
6. **Test rotation under load.** The safest rotation order: create new credential > update CI secret > verify new credential in a test run > revoke old credential.
7. **Audit debug mode.** `ACTIONS_RUNNER_DEBUG=true` and GitLab's `CI_DEBUG_TRACE: true` publish logs that contain environment variables. Document who is allowed to enable them and on which pipelines.

## 11. Knowledge check

Answers are in `exercises/L19_answers.md`.

1. **(Multiple choice)** Which GitHub Actions permission is required for a job to request an OIDC token?
   a) `contents: read`  b) `id-token: write`  c) `actions: read`  d) `packages: write`

2. **(Conceptual)** Explain why masking a secret does not protect against the leak path of a debug artifact.

3. **(Practical)** Write the OpenBao JWT role configuration that allows only jobs targeting the `production` environment on the `main` branch of `myorg/brewbase` to exchange tokens, with a 5-minute TTL.

4. **(Scenario)** A workflow uses `base64` to encode a secret before passing it to a tool. The encoded value appears in a log. Why is it not masked, and how do you fix it?

5. **(Conceptual)** Explain the OIDC token exchange: issuer, subject, audience, trust policy, and what each party verifies.

6. **(Scenario)** A developer pushes from `feature/new-auth`. The OIDC job requests a token for the `production` OpenBao role and receives `403`. Explain why this is correct behaviour and what the developer should do instead.

7. **(Practical)** Write the GitHub Actions YAML snippet that requests an OIDC token with audience `https://openbao.internal` and prints (masked) the JWT claims without leaking the full token.

8. **(Conceptual)** Compare GitHub Actions, GitLab CI and Azure Pipelines in how they provide OIDC tokens to jobs. What is the equivalent of `permissions: id-token: write` in GitLab?

## 12. Practical assignment

**Scenario.** The Brewbase security team found a leaked registry token in a debug log artifact and an OIDC migration that is half-finished and broken. You must fix both.

**Requirements.** Complete **C11-LAB19** and in addition:

1. Identify the exact line in the debug artifact where the static token appears and document the leak path.
2. Revoke the static token in Nexus and remove it from the GitHub repository secrets.
3. Start OpenBao locally and configure the JWT auth method with a role bound to the correct repository, environment, branch and audience.
4. Fix the workflow: use `permissions: id-token: write`, request the token with the correct audience, and exchange it for the registry credential via OpenBao.
5. Demonstrate that the production deployment succeeds from `main` with the OIDC-based job.
6. Demonstrate that a run from a feature branch is refused by OpenBao with a `403`.
7. Add `echo "::add-mask::$NEXUS_TOKEN"` before any use of the fetched token and show that the value is masked in the log.
8. Write a brief rotation runbook (one page) describing the steps to rotate the OpenBao JWT signing key without downtime.
9. `bash check.sh` prints PASS for every check.

Acceptance: evidence of the found leak, the fixed workflow run, the refused feature-branch run, the masked log line, and the rotation runbook. Hints: `exercises/L19_hints.md`. Reference solution: `exercises/L19_solution.md`.

## 13. Lesson summary

- Pipeline secrets are classified by blast radius: cloud keys > signing keys > registry tokens > deploy keys > webhook secrets; revoke first, investigate second.
- Secrets leak via logs, artifacts, environment variables, caches, fork PRs and debug mode; masking is a last-resort control, not a primary one.
- Each CI tool has scoped secret storage: GitHub environments, GitLab protected/masked variables, Jenkins credentials store, Azure secret variables and Key Vault-linked groups.
- OIDC workload identity replaces static credentials: the CI platform is an OIDC issuer, each job gets a short-lived JWT, and the external service (OpenBao, AWS IAM, Azure AD, GCP WIF) exchanges the JWT for a short-lived credential when the token's claims match the trust policy.
- Trust policies must be narrow: exact repository, branch, environment, audience; wildcards in the subject expand the blast radius to every repository that matches.
- Rotation order: create new > update CI secret > verify > revoke old; never revoke first.

**Next:** C11-L20 covers release management, versioning, changelogs and feature flags.

## 14. Further learning

All optional.

- **GitHub Actions OIDC documentation** (GitHub): requesting tokens, subject claims per event, AWS/Azure/GCP integration examples. https://docs.github.com/en/actions/security-guides/security-hardening-for-github-actions#using-openid-connect-to-access-cloud-resources
- **OpenBao documentation** (OpenBao community): JWT auth method, roles, trust policies. https://openbao.org/docs/auth/jwt/
- **OWASP CI/CD Security Top 10** (OWASP): CICD-SEC-6 (insufficient credential hygiene) and CICD-SEC-9 (improper artefact integrity). https://owasp.org/www-project-top-10-ci-cd-security-risks/
- **AWS IAM workload identity federation** (AWS): configuring an OIDC provider for GitHub Actions, IAM role trust policies. https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_providers_create_oidc.html
- **truffleHog** (trufflesecurity): secret scanning in git history and CI pipelines. https://github.com/trufflesecurity/trufflehog
