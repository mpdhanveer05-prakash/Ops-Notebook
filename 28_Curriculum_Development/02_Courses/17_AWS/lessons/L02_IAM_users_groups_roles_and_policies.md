---
id: C17-L02
title: "IAM: users, groups, roles and policies"
course: C17
module: C17-M1
lesson_number: 2
status: draft
validated_on: null
level: beginner
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Identity and Access Management (IAM) is the central nervous system of AWS security. Every API call to every AWS service is an authorisation decision: who is making the request, what are they asking to do, and does any policy allow it while no policy denies it? Getting IAM right is the difference between a Brewbase deployment where each component has exactly the access it needs and one where a compromised worker process can delete the production database.

This lesson builds the IAM foundation for the entire C17 course. You will write policies for the Brewbase team, understand the evaluation logic AWS applies to every request, choose between IAM users and IAM Identity Center for human access, and use the policy simulator and Access Analyzer to validate what you have written before it reaches production. You will also learn what not to do — the patterns that look convenient in development but become serious vulnerabilities in production.

By the end of this lesson you will have least-privilege roles for the Brewbase developer, read-only viewer, and admin identities, and you will be able to predict what any policy combination will allow or deny.

## 2. Prerequisites

- Completed C17-L01 (account secured, CLI configured)
- Completed C16-L16 (cloud IAM concepts — principals, policies, evaluation logic)
- Basic understanding of JSON syntax

## 3. Learning objectives

- Write identity-based policies with actions, resources and conditions for a Brewbase role
- Explain how IAM evaluates identity policies, resource policies, permissions boundaries and SCPs together
- Choose between IAM Identity Center, IAM users and roles for human access in a given account setup
- Test a policy with the IAM policy simulator and validate it with IAM Access Analyzer

## 4. Conceptual explanation

### Principals, users, groups, and roles

An IAM **principal** is any entity that can make a request to AWS: an IAM user, an IAM role, an AWS service, or a federated identity. The principal authenticates (proves who it is) and then requests an action on a resource.

**IAM users** are long-lived identities with static credentials (passwords and access keys). They were the original AWS identity model. For human access today, IAM Identity Center (formerly AWS SSO) is preferred because it provides short-lived credentials, centralised management, and integration with corporate identity providers. IAM users are still appropriate for service accounts in simple single-account setups without an organisation.

**IAM groups** are collections of users that share the same policies. Policies attached to a group apply to all users in it. Groups cannot be assumed by services (use roles for that) and cannot be used as principals in resource-based policies.

**IAM roles** are identities that any authenticated principal can assume (subject to a trust policy). Roles issue **temporary credentials** via AWS STS — they expire, cannot be shared, and leave an audit trail per assumption. Roles are the right model for all workload identities (EC2, Lambda, ECS tasks, Kubernetes pods) and for human access through IAM Identity Center.

### Policy grammar

An IAM policy is a JSON document with one or more **statements**. Each statement has:

- `Effect`: `"Allow"` or `"Deny"`
- `Action`: the API action(s) — e.g. `"s3:GetObject"` or `"ec2:*"`
- `Resource`: the ARN(s) the action applies to — e.g. `"arn:aws:s3:::brewbase-menu/*"`
- `Condition` (optional): additional constraints — e.g. requiring MFA, restricting to a region, requiring HTTPS

**NotAction** is a shortcut for "all actions except these". It is powerful and dangerous: `"NotAction": "iam:*"` on `"Effect": "Allow"` grants access to every AWS service except IAM — a much broader permission than it appears.

Example least-privilege policy for the Brewbase orders-api to read its S3 bucket:
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "ReadMenuImages",
      "Effect": "Allow",
      "Action": [
        "s3:GetObject",
        "s3:ListBucket"
      ],
      "Resource": [
        "arn:aws:s3:::brewbase-menu",
        "arn:aws:s3:::brewbase-menu/*"
      ]
    }
  ]
}
```

### Policy types

| Policy type | Attached to | Scope |
|---|---|---|
| AWS managed policy | AWS-maintained; you attach to users/roles/groups | Broad permissions for common use cases |
| Customer managed policy | You write; attach to users/roles/groups | Reusable across roles in your account |
| Inline policy | Embedded in a specific user/role/group | One-to-one; not reusable |
| Resource-based policy | The resource (S3 bucket, SQS queue, KMS key) | Grants access from other accounts or principals |
| Permissions boundary | Maximum permissions ceiling on a user or role | Cannot grant more than the boundary allows |
| SCP (Service Control Policy) | AWS Organization or OU | Cannot grant; only restricts |
| Session policy | Passed at AssumeRole time | Cannot grant more than the role's policies |

### IAM evaluation logic

AWS evaluates policies in this order for every API call:

1. **Explicit deny** — if any policy denies the action, it is denied. Period.
2. **SCP / RCP** — if an organisation policy restricts the action in this account, it is denied.
3. **Resource-based policy** — if the resource has a policy that allows access from this principal, it may be allowed (even without an identity policy, for same-account access via resource policy alone).
4. **Permissions boundary** — if the calling role has a boundary, the final permission is the intersection of the boundary and the identity policies.
5. **Session policy** — if the caller passed a session policy at AssumeRole, the intersection with the identity policies applies.
6. **Identity policy** — the user's or role's attached/inline policies; if there is an allow here (and no deny above), the action is permitted.
7. **Default deny** — if no explicit allow exists after checking all applicable policies, the action is denied.

### IAM Identity Center

IAM Identity Center (IdC) is the preferred way to give humans access to AWS accounts. With IdC:
- Users sign in once to the AWS access portal with their corporate credentials (or a built-in directory)
- They choose an account and permission set, which issues **short-lived credentials** (1-8 hours by default)
- Administrators manage access centrally with permission sets rather than per-account IAM users

**Important**: IAM Identity Center requires an AWS Organization. Enabling it on a Free plan account causes the account to join or form an organisation, which upgrades the Free plan account to the Paid plan and forfeits remaining credits. Use IAM users for single-account Free plan labs.

### Key terms

| Term | Definition |
|---|---|
| IAM user | A long-lived AWS identity with a username, optional password, and optional access keys |
| IAM role | A temporary identity that any trusted principal can assume; issues time-limited credentials via STS |
| IAM group | A collection of users that share policies; not a principal itself |
| Trust policy | The JSON policy on a role that lists who (which principals) can assume it |
| Permission policy | The JSON policy that defines what actions a user or role can take |
| Permissions boundary | A managed policy that caps the maximum permissions of a user or role |
| SCP | Service Control Policy — an organisation-level policy that restricts what can be allowed in member accounts |
| `arn:aws:iam::aws:policy/AdministratorAccess` | An AWS managed policy granting full access to all services and resources |
| IAM policy simulator | A console tool that lets you test what a policy allows or denies for a given action and resource |
| IAM Access Analyzer | A service that validates policy grammar, checks for over-permissive patterns, and finds resources shared externally |
| `aws:MultiFactorAuthPresent` | A condition key that is true when the caller authenticated with MFA |
| `aws:RequestedRegion` | A condition key that restricts actions to specific regions |

## 5. Architecture and working principles

```mermaid
%% C17-D02 — IAM policy evaluation order in AWS
flowchart TD
    REQ["API Request\n(Principal + Action + Resource)"]
    REQ --> SCP

    SCP{"SCP / RCP\ndenies?"}
    SCP -->|"Yes → DENY"| DENY["❌ Denied"]
    SCP -->|No| RBDENY

    RBDENY{"Explicit deny\nin any policy?"}
    RBDENY -->|"Yes → DENY"| DENY
    RBDENY -->|No| RBALLOW

    RBALLOW{"Resource-based\npolicy allows?"}
    RBALLOW -->|"Yes (and same account\nor cross-account allow)"| BOUNDARY

    RBALLOW -->|No| BOUNDARY

    BOUNDARY{"Permissions\nboundary?"}
    BOUNDARY -->|"Restricts action → DENY"| DENY
    BOUNDARY -->|"Allows or absent"| SESSION

    SESSION{"Session\npolicy?"}
    SESSION -->|"Restricts action → DENY"| DENY
    SESSION -->|"Allows or absent"| IDENTITY

    IDENTITY{"Identity policy\nallows?"}
    IDENTITY -->|"Yes → ALLOW"| ALLOW["✅ Allowed"]
    IDENTITY -->|"No → implicit DENY"| DENY

    style DENY fill:#ffe0e0
    style ALLOW fill:#e0ffe0
    style REQ fill:#e0e8ff
```

## 6. Real-world engineering examples

**Least-privilege developer role**: A Brewbase developer role allows `ec2:Describe*`, `s3:GetObject` on the menu bucket, `logs:*` on the app log group, `rds:Describe*`, and nothing else. When a developer's credentials are compromised, the attacker cannot create new instances, modify IAM, or access the production database — the breach is contained.

**Permissions boundary preventing privilege escalation**: An engineer writes a policy that includes `iam:CreateRole` and `iam:AttachRolePolicy`. Without a boundary, they could create a role with `AdministratorAccess` and assume it, bypassing their own restrictions. A permissions boundary set to a maximum policy (e.g. no `iam:*`) means even a role they create cannot exceed the boundary.

**Condition keys preventing broad access**: The Brewbase S3 bucket policy includes `"Condition": {"Bool": {"aws:SecureTransport": "false"}, "Effect": "Deny"}`. Any request over HTTP is denied, even from an IAM principal that otherwise has permission. Condition keys make policies defence-in-depth rather than single-layer controls.

## 7. Technical demonstration

### Create the Brewbase developer role

```bash
# 1. Create the trust policy (who can assume this role)
cat > /tmp/brewbase-dev-trust.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {"AWS": "arn:aws:iam::123456789012:user/brewbase-admin"},
      "Action": "sts:AssumeRole",
      "Condition": {
        "Bool": {"aws:MultiFactorAuthPresent": "true"}
      }
    }
  ]
}
EOF

# 2. Create the role
aws iam create-role \
  --role-name brewbase-developer \
  --assume-role-policy-document file:///tmp/brewbase-dev-trust.json \
  --description "Least-privilege role for Brewbase developers"

# 3. Create the permissions policy
cat > /tmp/brewbase-dev-policy.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "EC2ReadOnly",
      "Effect": "Allow",
      "Action": ["ec2:Describe*", "ec2:Get*"],
      "Resource": "*"
    },
    {
      "Sid": "S3MenuBucketRead",
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:ListBucket"],
      "Resource": [
        "arn:aws:s3:::brewbase-menu",
        "arn:aws:s3:::brewbase-menu/*"
      ]
    },
    {
      "Sid": "CloudWatchLogsRead",
      "Effect": "Allow",
      "Action": ["logs:GetLogEvents", "logs:FilterLogEvents", "logs:DescribeLogGroups", "logs:DescribeLogStreams"],
      "Resource": "arn:aws:logs:*:123456789012:log-group:/brewbase/*"
    },
    {
      "Sid": "RDSReadOnly",
      "Effect": "Allow",
      "Action": ["rds:Describe*"],
      "Resource": "*"
    }
  ]
}
EOF

aws iam create-policy \
  --policy-name brewbase-developer-policy \
  --policy-document file:///tmp/brewbase-dev-policy.json

# 4. Attach the policy to the role
aws iam attach-role-policy \
  --role-name brewbase-developer \
  --policy-arn arn:aws:iam::123456789012:policy/brewbase-developer-policy
```

### Test with the IAM Policy Simulator

```bash
# Simulate an allowed action
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::123456789012:role/brewbase-developer \
  --action-names "ec2:DescribeInstances" \
  --resource-arns "*"
# Expected: EvalDecision: allowed

# Simulate a denied action
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::123456789012:role/brewbase-developer \
  --action-names "ec2:TerminateInstances" \
  --resource-arns "arn:aws:ec2:ap-south-1:123456789012:instance/i-0abcdef1234567890"
# Expected: EvalDecision: implicitDeny
```

### Validate with Access Analyzer

```bash
aws accessanalyzer validate-policy \
  --policy-document file:///tmp/brewbase-dev-policy.json \
  --policy-type IDENTITY_POLICY
# Expected: findings: [] (no issues)
```

## 8. Hands-on lab

See [LAB02 — Least-privilege roles for the Brewbase team](../labs/LAB02_Least-privilege_roles_for_the_Brewbase_team/README.md) for the full instructions.

Lab summary:
- Create developer and read-only roles with the policies demonstrated above
- Create an admin role that requires MFA to assume
- Create an IAM user (or Identity Center user on a Paid-plan organisation) who can only assume those roles
- Validate policies with Access Analyzer and confirm they pass
- Test each role in the policy simulator to verify exactly the listed actions are allowed
- Success: assuming each role allows exactly the listed actions in the provided test matrix

## 9. Common mistakes and troubleshooting
- **Using `*` as the resource**: `"Resource": "*"` on `ec2:TerminateInstances` allows terminating any instance in the account including production. Always scope resources to ARNs with account ID and region, or use tags with conditions.
- **Confusing `NotAction` with `Action`**: `"Effect": "Allow", "NotAction": "iam:*"` grants access to all AWS services except IAM — far broader than intended. Use `NotAction` only with `"Effect": "Deny"` or when you explicitly intend to allow everything except listed actions.
- **Attaching `AdministratorAccess` to service roles**: EC2 instances, Lambda functions, and ECS tasks rarely need admin access. Give them only the specific permissions they need. Admin access on a compromised workload identity is a full account takeover.
- **Forgetting the trust policy**: A role with a permissions policy but an incorrect trust policy cannot be assumed by anyone. Always verify who is listed in `Principal` in the trust policy.
- **Forgetting `iam:PassRole`**: Launching an EC2 instance with an instance profile requires `iam:PassRole` permission on the calling identity. This is a commonly missed permission that causes "not authorised to perform iam:PassRole" errors.
- **MFA conditions only on the role assumption**: Adding `aws:MultiFactorAuthPresent` to the trust policy requires MFA at role assumption time. It does not prevent a session token obtained before MFA from being used to assume the role. Condition keys work at request evaluation time.

## 10. Best practices

- **Start with AWS managed policies for learning; write customer managed policies for production**: AWS managed policies are broad but convenient. For production Brewbase roles, write specific customer managed policies that name exact actions and resources.
- **Use IAM Access Analyzer policy validation before attaching any policy**: It catches grammar errors, security warnings (e.g. `*` on sensitive actions), and suggestions in seconds.
- **Apply permissions boundaries to developer-created roles**: When developers can create roles, add a boundary that prevents the roles from exceeding the developer's own permissions, preventing privilege escalation.
- **Prefer roles over IAM users for all workloads**: Roles issue temporary credentials that expire automatically. IAM user access keys are long-lived and must be rotated manually.
- **Require MFA for all human-access roles**: Add `"Condition": {"Bool": {"aws:MultiFactorAuthPresent": "true"}}` to the trust policy of every role used by humans.
- **Document every policy**: Use the `Description` field on policies and the `Sid` (Statement ID) field on statements. `"Sid": "AllowS3MenuRead"` is far more auditable than a blank statement ID.

## 11. Knowledge check

1. **A developer's IAM user has an identity policy that allows `s3:PutObject` on the `brewbase-menu` bucket. The bucket policy denies `s3:PutObject` from any principal without the condition `aws:SecureTransport: true`. The developer runs `aws s3 cp image.jpg s3://brewbase-menu/ --no-verify-ssl`. What is the result?**

<details><summary>Answer</summary>
Denied. The bucket policy is a resource-based policy with an explicit deny for requests where `aws:SecureTransport` is false (which is the case for `--no-verify-ssl`). An explicit deny in any policy overrides any allow, regardless of the identity policy. The developer must use HTTPS (the default for the CLI, without `--no-verify-ssl`) for the action to succeed.
</details>

2. **Write a condition that allows `ec2:TerminateInstances` only when the instance has the tag `Env=lab` and the caller has authenticated with MFA.**

<details><summary>Answer</summary>
```json
"Condition": {
  "StringEquals": {
    "ec2:ResourceTag/Env": "lab"
  },
  "Bool": {
    "aws:MultiFactorAuthPresent": "true"
  }
}
```
Both conditions must be true (implicit AND). Instances tagged `Env=prod` or requests without MFA are denied.
</details>

3. **A role has an identity policy with `Allow ec2:*` and a permissions boundary with `Allow s3:*`. What can the role actually do?**

<details><summary>Answer</summary>
Nothing. The effective permissions are the intersection of the identity policy and the permissions boundary. The identity policy allows only EC2 actions; the boundary allows only S3 actions. Their intersection is empty — no actions are allowed by both. This is a common trap when setting boundaries: they must include the actions the role needs to perform.
</details>

4. **What is the minimum set of permissions a Brewbase admin user needs to launch an EC2 instance with an instance profile (the `brewbase-instance-role`)?**

<details><summary>Answer</summary>
At minimum: `ec2:RunInstances` (with appropriate resource constraints), `iam:PassRole` on the specific instance role ARN, and permissions to describe the VPC, subnets, and security groups (`ec2:Describe*`). Without `iam:PassRole`, the launch fails with "not authorized to perform iam:PassRole on resource arn:aws:iam::ACCOUNT:role/brewbase-instance-role".
</details>

5. **What is the difference between IAM Identity Center and IAM users for human AWS access?**

<details><summary>Answer</summary>
IAM Identity Center provides centralised sign-in through an access portal, issues short-lived credentials (1-8 hours by default), integrates with corporate identity providers (Azure AD, Okta, etc.), and manages access across multiple accounts from a single place. IAM users have long-lived credentials (passwords and access keys) that must be rotated manually, exist per-account, and have no central portal. IAM Identity Center is preferred for all human access in production. Important: IdC requires an AWS Organization, which upgrades a Free plan account.
</details>

6. **You run `aws iam simulate-principal-policy` and the result is `EvalDecision: explicitDeny`. Which policy type most likely caused this?**

<details><summary>Answer</summary>
An explicit deny can come from any policy type: a Deny statement in the identity policy, the resource-based policy, a permissions boundary, or an SCP. The simulator output includes `MatchedStatements` which lists the specific statement that caused the deny. Check `MatchedStatements[*].SourcePolicyType` to identify whether it was an IAM policy, an SCP, a permissions boundary, or another type.
</details>

7. **A new engineer creates an IAM role with `iam:CreateRole` and `iam:AttachRolePolicy` in their identity policy. What privilege escalation risk does this create, and how do permissions boundaries mitigate it?**

<details><summary>Answer</summary>
With `iam:CreateRole` and `iam:AttachRolePolicy`, the engineer can create a role with `AdministratorAccess`, then assume that role to gain full account access — bypassing their own more restricted identity policy. A permissions boundary on the engineer's user caps their effective permissions. If the boundary excludes `iam:*`, the roles they create also cannot exceed the boundary (the boundary applies to users and roles they create when you configure it properly), preventing escalation.
</details>

8. **IAM Access Analyzer reports a `SECURITY_WARNING` on this statement: `{"Effect": "Allow", "Action": "iam:*", "Resource": "*"}`. Why, and what would you change?**

<details><summary>Answer</summary>
`iam:*` on `*` grants the role the ability to create users, roles, and policies with any permissions — including `AdministratorAccess` — enabling privilege escalation. Access Analyzer flags this as a security warning because IAM administrative actions are high-risk. The fix depends on the use case: for a CI/CD pipeline that creates roles, scope to specific actions (`iam:CreateRole`, `iam:AttachRolePolicy`) with resource ARN conditions (e.g. `arn:aws:iam::*:role/brewbase-*`). For read-only audit use, allow only `iam:List*` and `iam:Get*`.
</details>

## 12. Practical assignment

Design and document the full IAM role model for Brewbase's AWS deployment:

1. List the four roles needed: `brewbase-developer`, `brewbase-readonly`, `brewbase-admin` (MFA required), and `brewbase-instance-role` (for EC2 and ECS tasks).
2. For each role, write a one-paragraph description of what it can and cannot do.
3. Write the JSON permissions policy for `brewbase-readonly` (must allow: describe EC2, S3 ListBucket+GetObject on brewbase-menu, describe RDS and ELB; must deny: nothing explicit, but no write actions).
4. Write the trust policy for `brewbase-admin` requiring MFA.
5. Validate both JSON documents with `aws accessanalyzer validate-policy --policy-type IDENTITY_POLICY` and record the output.

## 13. Lesson summary

- IAM policies are JSON documents with Effect, Action, Resource, and optional Condition; AWS managed policies are broad, customer managed policies are specific, and inline policies are one-to-one
- AWS evaluates every API call with explicit deny winning, then SCPs, resource policies, boundaries, session policies, and identity policies — default deny applies if no allow is found
- Roles issue short-lived temporary credentials and are the right model for all workloads and human access through IAM Identity Center; IAM users with long-lived keys are legacy for humans
- The IAM policy simulator and Access Analyzer policy validation should be used before attaching any policy to a production identity
- Least privilege means naming specific actions and resource ARNs — never `*` on sensitive actions like `iam:*`, `ec2:TerminateInstances`, or `s3:DeleteObject` without tight resource and condition constraints

## 14. Further learning

- [IAM Policy Grammar Reference](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_grammar.html) — Complete syntax reference for all policy elements
- [IAM Policy Evaluation Logic](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_evaluation-logic.html) — The authoritative evaluation flow with cross-account considerations
- [IAM Access Analyzer Policy Validation](https://docs.aws.amazon.com/IAM/latest/UserGuide/access-analyzer-policy-validation.html) — Finding types, how to interpret results, and integration into CI/CD
- [IAM Identity Center](https://docs.aws.amazon.com/singlesignon/latest/userguide/what-is.html) — Setting up centralised human access with permission sets
- [AWS IAM Best Practices](https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html) — Official best practice guide covering least privilege, rotation, and boundary policies
