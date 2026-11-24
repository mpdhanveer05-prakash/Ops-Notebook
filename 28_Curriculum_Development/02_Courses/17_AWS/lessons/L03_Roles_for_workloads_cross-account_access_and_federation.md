---
id: C17-L03
title: "Roles for workloads, cross-account access and federation"
course: C17
module: C17-M1
lesson_number: 3
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

The IAM role model extends beyond humans. Every Brewbase component that calls an AWS API — the orders-api reading from S3, the worker writing to SQS, the CI pipeline deploying a new ECS task — needs an identity. The answer is never an IAM user with long-lived access keys stored in environment variables or configuration files. The answer is always a role that provides temporary credentials automatically, leaves an audit trail per assumption, and can be revoked without hunting down hard-coded keys.

This lesson covers three patterns that together eliminate the need for long-lived credentials in Brewbase: EC2 instance profiles that deliver credentials through the metadata service, cross-account role assumption for multi-account architectures, and OIDC federation that lets a CI/CD pipeline prove who it is using a verifiable JWT rather than a stored secret.

## 2. Prerequisites

- Completed C17-L02 (IAM policies and roles)
- Completed C16-L05 (cloud-init and instance bootstrapping concept)
- Understanding of JWT tokens and OIDC at a concept level (optional but helpful)

## 3. Learning objectives

- Configure an instance profile and explain how EC2 obtains temporary credentials through IMDSv2
- Write a trust policy for cross-account role assumption with conditions
- Explain OIDC federation from a CI system to an AWS role without stored keys
- Diagnose expired or wrong-account credentials from STS error messages

## 4. Conceptual explanation

### Instance profiles and IMDSv2

An **instance profile** is a container for an IAM role that can be attached to an EC2 instance. When an instance has an instance profile, the EC2 service automatically delivers temporary credentials through the **Instance Metadata Service (IMDS)** at `http://169.254.169.254/latest/meta-data/iam/security-credentials/<role-name>`.

**IMDSv2** (the current version) requires a session token obtained via a PUT request before credentials can be fetched. This prevents a class of attacks called Server-Side Request Forgery (SSRF), where a malicious web request tricks the application into fetching the metadata endpoint and leaking credentials to an attacker.

```bash
# IMDSv2: get a session token first (TTL 21600 seconds = 6 hours)
TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")

# Then fetch credentials
curl -s -H "X-aws-ec2-metadata-token: $TOKEN" \
  http://169.254.169.254/latest/meta-data/iam/security-credentials/brewbase-instance-role
```

The response includes `AccessKeyId`, `SecretAccessKey`, `Token` (session token), and `Expiration`. The AWS CLI and SDKs handle this automatically — you should never need to call IMDS manually in application code.

**Hop limit**: The IMDSv2 token is valid for one network hop by default. When running containers on EC2, increase the hop limit to 2:
```bash
aws ec2 modify-instance-metadata-options \
  --instance-id i-0abc123 \
  --http-put-response-hop-limit 2 \
  --http-endpoint enabled \
  --http-tokens required
```

### Cross-account role assumption

In a multi-account Brewbase setup, the deployment pipeline in account A (CI/CD) may need to deploy to account B (production). The pattern:

1. Create a deployment role in account B with a trust policy allowing account A to assume it
2. The CI/CD pipeline in account A calls `sts:AssumeRole` targeting the account B role ARN
3. STS returns temporary credentials scoped to account B
4. The pipeline uses those credentials to deploy

Trust policy in account B:
```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {"AWS": "arn:aws:iam::ACCOUNT_A_ID:role/ci-pipeline-role"},
    "Action": "sts:AssumeRole",
    "Condition": {
      "StringEquals": {"sts:ExternalId": "brewbase-prod-deployment-XK9J2"}
    }
  }]
}
```

The **External ID** condition prevents the confused-deputy problem: without it, any role in account A could be tricked into assuming the deployment role by a malicious third party who knows the role ARN.

### OIDC federation for CI/CD

GitHub Actions, GitLab CI, and other CI systems support OIDC: they issue a signed JWT for each job, and AWS can verify that JWT against the CI provider's JWKS endpoint. This eliminates stored AWS credentials in CI entirely.

Setup:
1. Create an IAM OIDC identity provider in AWS pointing to `https://token.actions.githubusercontent.com`
2. Create an IAM role with a trust policy that accepts JWTs from that provider
3. Scope the trust to a specific repository and branch using conditions

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {
      "Federated": "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
    },
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringEquals": {
        "token.actions.githubusercontent.com:aud": "sts.amazonaws.com"
      },
      "StringLike": {
        "token.actions.githubusercontent.com:sub": "repo:myorg/brewbase:ref:refs/heads/main"
      }
    }
  }]
}
```

### Credential provider chain

The AWS CLI and SDKs try credential sources in this order:
1. `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` environment variables
2. `~/.aws/credentials` file (named profile)
3. Instance Metadata Service (on EC2)
4. ECS container metadata endpoint (on ECS/Fargate tasks)
5. IAM Identity Center / SSO credentials

For Brewbase components running on EC2 or Fargate, never set environment variables or credential files — let the provider chain reach the metadata endpoint automatically.

### Key terms

| Term | Definition |
|---|---|
| Instance profile | A container for an IAM role that can be attached to an EC2 instance |
| IMDS | Instance Metadata Service — the HTTP endpoint at 169.254.169.254 that delivers temporary credentials to instances |
| IMDSv2 | The current IMDS version requiring a session token (PUT-first) to prevent SSRF attacks |
| Hop limit | The number of network hops the IMDSv2 token is valid for; set to 2 for containers on EC2 |
| Cross-account role assumption | Using `sts:AssumeRole` to obtain credentials in a different AWS account |
| External ID | A condition value in a cross-account trust policy that prevents confused-deputy attacks |
| OIDC | OpenID Connect — a protocol for federated identity; CI systems issue JWTs that AWS verifies |
| `sts:AssumeRoleWithWebIdentity` | The STS action used when exchanging an OIDC JWT for AWS credentials |
| Credential provider chain | The ordered list of locations where the CLI/SDK looks for credentials |
| Role chaining | Assuming a role from within a session already assumed from another role; limited to 1-hour sessions |

## 5. Architecture and working principles

```mermaid
%% C17-D01 — Brewbase AWS journey (reference — see L01)
graph LR
    subgraph "Credential Delivery Patterns"
        A["EC2 Instance\n(brewbase-web)"] -->|"IMDSv2\nhttp://169.254..."| B["Instance Profile\n(brewbase-instance-role)"]
        B --> C["Temporary credentials\n(expire ~1 hour)"]

        D["GitHub Actions\nCI job"] -->|"OIDC JWT"| E["IAM OIDC Provider\ntoken.actions.githubusercontent.com"]
        E -->|"AssumeRoleWithWebIdentity"| F["CI deploy role\n(no stored keys)"]

        G["Account A role"] -->|"AssumeRole + ExternalId"| H["Account B\ndeployment role"]
    end
```

## 6. Real-world engineering examples

**Container SSRF attack prevented by IMDSv2**: In 2019, the Capital One breach occurred partly because IMDS v1 credentials were accessible via SSRF from a compromised WAF. IMDSv2's PUT-first token makes this class of attack significantly harder. All new Brewbase EC2 instances and ECS tasks must have `HttpTokens: required`.

**CI/CD without secrets**: A team using GitHub Actions no longer stores `AWS_ACCESS_KEY_ID` in repository secrets. The workflow requests a JWT from GitHub's OIDC provider and exchanges it for a 15-minute AWS role session. If the token is intercepted, it cannot be used outside the CI context and expires in minutes.

**Cross-account deployment pipeline**: The Brewbase staging account (account B) has a `brewbase-staging-deployer` role that trusts only the specific CI role ARN in the tools account (account A). The External ID prevents any other principal in account A from accidentally assuming the staging deployer role.

## 7. Technical demonstration

```bash
# 1. Create the Brewbase instance role
cat > /tmp/instance-trust.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {"Service": "ec2.amazonaws.com"},
    "Action": "sts:AssumeRole"
  }]
}
EOF

aws iam create-role \
  --role-name brewbase-instance-role \
  --assume-role-policy-document file:///tmp/instance-trust.json

# 2. Attach a policy (S3 read, SSM access, CloudWatch logs)
aws iam attach-role-policy \
  --role-name brewbase-instance-role \
  --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore

# 3. Create the instance profile
aws iam create-instance-profile --instance-profile-name brewbase-instance-profile
aws iam add-role-to-instance-profile \
  --instance-profile-name brewbase-instance-profile \
  --role-name brewbase-instance-role

# 4. Create the OIDC provider for GitHub Actions
aws iam create-open-id-connect-provider \
  --url https://token.actions.githubusercontent.com \
  --client-id-list sts.amazonaws.com \
  --thumbprint-list 1b511abead59c6ce207077c0bf0e0043b1382612

# 5. Test cross-account assumption (requires CLI profile for account A)
aws sts assume-role \
  --role-arn arn:aws:iam::ACCOUNT_B:role/brewbase-staging-deployer \
  --role-session-name ci-deploy-$(date +%s) \
  --external-id brewbase-prod-deployment-XK9J2 \
  --profile account-a-profile
```

## 8. Hands-on lab

See [LAB03 — Give Brewbase workloads identities instead of keys](../labs/LAB03_Give_Brewbase_workloads_identities_instead_of_keys/README.md) for the full instructions.

Lab summary:
- Create the `brewbase-instance-role` and `brewbase-instance-profile` used by all EC2 instances
- Create an IAM OIDC provider for GitHub Actions scoped to one repository and branch
- Demonstrate cross-account role assumption between two CLI profiles
- Verify: `aws sts get-caller-identity` shows the assumed-role ARN; no access keys exist on any role

## 9. Common mistakes and troubleshooting
- **Setting `--http-tokens optional` on instances**: This allows IMDSv1 fallback, re-enabling SSRF risk. Always require IMDSv2.
- **Forgetting the hop limit for containers**: Containers launched on EC2 (not Fargate) go through one extra network hop to reach IMDS. Without `--http-put-response-hop-limit 2`, the metadata call returns 401 and the application gets no credentials.
- **Using `Principal: {"AWS": "*"}` in a trust policy**: This allows any AWS principal to assume the role, subject only to the External ID condition. For cross-account trust, always name the specific account ID or role ARN.
- **Chaining roles and hitting the 1-hour limit**: Assumed-role sessions that assume another role (role chaining) are capped at 1 hour regardless of the `--duration-seconds` requested. If your pipeline needs longer, assume directly from IAM credentials, not from another role.
- **Storing the GitHub OIDC thumbprint statically**: The thumbprint can change when GitHub rotates their TLS certificate. Automate thumbprint verification or use the AWS-managed `sts.amazonaws.com` audience which does not require manual thumbprint management.
- **Missing `iam:PassRole`**: Creating an EC2 instance with an instance profile requires `iam:PassRole` permission on the role being passed. The error message is "not authorized to perform: iam:PassRole on resource: arn:aws:iam::...:role/brewbase-instance-role".

## 10. Best practices

- **Require IMDSv2 at the account level**: Use an SCP or IAM condition `"ec2:MetadataHttpTokens": "required"` to prevent launching instances with IMDSv1 enabled.
- **Set short role session durations for CI**: 15-minute sessions (`--duration-seconds 900`) for deployment pipelines reduce the exposure window if a token is captured.
- **Use OIDC over stored keys for all CI/CD**: Every major CI platform supports OIDC federation. Stored AWS access keys in CI secrets are a persistent breach risk.
- **Scope OIDC trust to branch and repository**: The `sub` condition `repo:myorg/brewbase:ref:refs/heads/main` limits federation to the main branch of one repository. Never use `repo:myorg/*` in production.
- **Audit instance profiles quarterly**: Run `aws ec2 describe-instances --query 'Reservations[*].Instances[*].IamInstanceProfile'` to find instances without profiles (using embedded credentials) or with overly broad profiles.
- **Tag roles with owner and purpose**: `Owner=brewbase-team`, `ManagedBy=terraform`, `Purpose=ec2-instance-credential` make IAM resources auditable during security reviews.

## 11. Knowledge check

1. **Why does IMDSv2 require a PUT request before credentials can be fetched, while IMDSv1 allowed a plain GET?**

<details><summary>Answer</summary>
SSRF (Server-Side Request Forgery) attacks exploit HTTP redirects and GET requests. A malicious payload can trick a web application into making a GET request to `http://169.254.169.254/latest/meta-data/iam/security-credentials/` and leaking the response to an attacker. CSRF protections prevent PUT requests from being made cross-origin in browsers, and most SSRF attack vectors cannot issue PUT requests with custom headers. IMDSv2's PUT-first token creates a session that is much harder to obtain via SSRF.
</details>

2. **An ECS task running on EC2 (not Fargate) cannot retrieve credentials from IMDS. The error is `HttpPutResponseHopLimit exceeded`. What is the fix?**

<details><summary>Answer</summary>
Increase the hop limit to 2 on the underlying EC2 instance: `aws ec2 modify-instance-metadata-options --instance-id i-0abc --http-put-response-hop-limit 2 --http-tokens required`. The container adds one network hop between the application and IMDS. With the default hop limit of 1, the PUT request for the IMDSv2 token never reaches IMDS from inside the container.
</details>

3. **What is the confused-deputy problem in cross-account role assumption, and how does the External ID condition prevent it?**

<details><summary>Answer</summary>
The confused-deputy problem: if a third party knows a role ARN in your account, they can trick one of your services (e.g. a monitoring tool) into assuming that role, using the monitoring tool's legitimate permissions as a "deputy". The External ID is a shared secret that the role owner chooses and communicates to the legitimate caller. The trust policy requires the caller to present this ID. A third party who knows only the role ARN cannot present the External ID, so the assumption is denied.
</details>

4. **What STS action is used when exchanging a GitHub Actions OIDC JWT for AWS credentials? How is it different from `sts:AssumeRole`?**

<details><summary>Answer</summary>
`sts:AssumeRoleWithWebIdentity` is used for OIDC JWT exchange. Unlike `sts:AssumeRole`, it does not require the caller to already be an AWS principal (IAM user or role) — instead the caller presents a JWT from an OIDC provider that AWS verifies against the provider's JWKS endpoint. The trust policy lists the federated OIDC provider ARN as the principal rather than an IAM ARN. The resulting credentials are functionally identical (Access Key ID, Secret, Token) but the audit trail shows the federated identity.
</details>

5. **A Brewbase application running on an EC2 instance calls `boto3.client('s3').list_buckets()`. The call fails with `botocore.exceptions.NoCredentialsError`. The instance has an instance profile. What are the two most likely causes?**

<details><summary>Answer</summary>
(1) The instance profile was attached after the instance was launched but the application started before the profile propagated. Wait a few minutes and retry, or restart the application. (2) The instance was launched with `--http-tokens optional` and the application was coded to skip the IMDSv2 session token, then a metadata option changed. Check `aws ec2 describe-instances --instance-id i-0abc --query 'Reservations[*].Instances[*].MetadataOptions'` and verify `HttpTokens: required` is set and the application sends the PUT header. Also check the instance profile is actually attached: `aws ec2 describe-instances --query 'Reservations[*].Instances[*].IamInstanceProfile'`.
</details>

6. **You call `aws sts assume-role` and receive `ExpiredTokenException`. What is the most likely cause?**

<details><summary>Answer</summary>
The calling identity's credentials have expired. If you are assuming from an assumed-role session, the parent session's token has passed its expiry time. If you are using an IAM user's access keys, the keys themselves cannot expire, but a session token obtained via `get-session-token` can. The fix is to refresh the calling credentials: re-login via `aws sso login` for Identity Center profiles, re-call `aws sts get-session-token` for MFA-required profiles, or re-run the OIDC flow for CI pipelines.
</details>

7. **In the credential provider chain, an environment variable `AWS_ACCESS_KEY_ID` is set for the system. A developer also has a `brewbase-lab` profile in `~/.aws/credentials`. An EC2 instance also has an instance profile. When the application runs on EC2, which credentials does it use?**

<details><summary>Answer</summary>
The environment variables (`AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY`) take highest priority in the provider chain. If those environment variables are set on the EC2 instance, the application uses them even though an instance profile is attached. This is a common misconfiguration: a developer's local credentials in an environment variable on a production instance. The fix is to remove the environment variables and rely on the instance profile.
</details>

8. **Why should OIDC trust conditions use `StringLike` with a full repository path rather than `StringLike` with just an organisation prefix like `repo:myorg/*`?**

<details><summary>Answer</summary>
`repo:myorg/*` allows any repository in the organisation to assume the role, including forks, test repositories, and repositories owned by other teams. If a contributor to a less secure repository in the organisation can trigger a workflow, they gain access to the production deployment role. Scoping to `repo:myorg/brewbase:ref:refs/heads/main` limits federation to the main branch of exactly one repository, reducing the blast radius if any other repository is compromised.
</details>

## 12. Practical assignment

1. Create the `brewbase-instance-role` with the `AmazonSSMManagedInstanceCore` policy and an instance profile.
2. Create an IAM OIDC identity provider for `https://token.actions.githubusercontent.com` (even if you do not have a GitHub Actions workflow to test it with).
3. Write the trust policy for a CI deployment role that allows only the main branch of your repository to assume it.
4. Use `aws accessanalyzer validate-policy --policy-type RESOURCE_POLICY` to validate the trust policy.
5. Record the instance profile ARN — it will be used in C17-LAB11.

## 13. Lesson summary

- Instance profiles deliver temporary IAM role credentials to EC2 instances through IMDSv2 at `http://169.254.169.254`; always require IMDSv2 (`HttpTokens: required`) and set hop limit to 2 for containers
- Cross-account role assumption uses `sts:AssumeRole` with a trust policy naming the calling account or role ARN; the External ID condition prevents confused-deputy attacks
- OIDC federation lets CI/CD pipelines authenticate without stored AWS credentials; GitHub Actions JWTs are verified by AWS against GitHub's JWKS endpoint
- The credential provider chain searches environment variables first, then config files, then IMDS — never set credential environment variables on production EC2 instances
- Always diagnose STS errors from the caller side: `ExpiredTokenException` means refresh the calling credentials; `AccessDenied on sts:AssumeRole` means check the trust policy principal and conditions

## 14. Further learning

- [IAM Roles for EC2](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/iam-roles-for-amazon-ec2.html) — Instance profiles, IMDS, and credential delivery
- [IMDSv2 documentation](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/configuring-instance-metadata-service.html) — Session-oriented instance metadata and security recommendations
- [GitHub Actions OIDC with AWS](https://docs.github.com/en/actions/security-for-github-actions/security-hardening-your-deployments/configuring-openid-connect-in-amazon-web-services) — Step-by-step OIDC setup for GitHub Actions
- [AWS STS API reference](https://docs.aws.amazon.com/STS/latest/APIReference/welcome.html) — AssumeRole, AssumeRoleWithWebIdentity, GetCallerIdentity, and error codes
- [Confused Deputy Problem](https://docs.aws.amazon.com/IAM/latest/UserGuide/confused-deputy.html) — AWS documentation on the cross-account attack pattern and External ID mitigation
