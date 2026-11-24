---
id: C17-L29
title: "Troubleshooting: the alarm that never fired and the change nobody admits"
course: C17
module: C17-M6
lesson_number: 29
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 90
---

## 1. Lesson introduction

AWS Organizations lets you manage multiple AWS accounts centrally — consolidated billing, centralized governance, and automated account provisioning. Service Control Policies (SCPs) define the maximum permissions that can be granted in member accounts, acting as guardrails that even account root users cannot override.

For Brewbase, the organization has four accounts: Management (billing, audit), Shared Services (logging, networking), Production, and Development. SCPs prevent developers from accidentally deploying to Production directly and enforce security baselines (all data must be encrypted, no public S3 buckets) across all accounts.

## 2. Prerequisites

- Completed C17-L08 (IAM — SCPs interact with IAM policies)
- Completed C17-L03 (AWS Organisations diagram from earlier modules)

## 3. Learning objectives

- Explain the Organizations structure: root, OUs, accounts, SCPs
- Write SCPs that deny specific actions (disable region, unencrypted S3)
- Understand how SCPs interact with IAM policies (AND logic)
- Use AWS Control Tower to set up a landing zone with pre-built guardrails

## 4. Conceptual explanation

### Organizations structure

```
Root
├── Management Account (payer account — consolidated billing)
├── OU: Security
│   └── Log Archive Account
│   └── Audit Account
├── OU: Infrastructure
│   └── Shared Services Account (Transit Gateway, Route 53 Resolver)
├── OU: Workloads
│   ├── OU: Production
│   │   └── Brewbase Production Account
│   └── OU: Development
│       └── Brewbase Development Account
```

An SCP attached to an OU applies to all accounts and OUs nested within it. An SCP attached to the Root applies to all accounts in the organization (including the Management account, though management accounts are exempt from SCPs by default in some configurations).

### SCP evaluation logic

SCPs do **not** grant permissions — they define the **maximum** boundary of what IAM policies can grant. The effective permission = (IAM policies) **AND** (SCPs on account). If an SCP denies an action, no IAM policy can allow it, not even the account root user.

```
Effective permission = Allowed by IAM policy  ∩  Not denied by SCP
```

An IAM administrator in a member account cannot grant permissions that the SCP has denied for that account.

### Common SCP patterns

**Deny all actions outside approved regions:**
```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "DenyOutsideApprovedRegions",
    "Effect": "Deny",
    "NotAction": [
      "iam:*", "sts:*", "cloudfront:*", "route53:*",
      "support:*", "trustedadvisor:*"
    ],
    "Resource": "*",
    "Condition": {
      "StringNotEquals": {
        "aws:RequestedRegion": ["ap-south-1", "ap-southeast-1"]
      }
    }
  }]
}
```

**Deny public S3 buckets:**
```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "DenyPublicS3",
    "Effect": "Deny",
    "Action": [
      "s3:PutBucketPublicAccessBlock",
      "s3:DeletePublicAccessBlock"
    ],
    "Resource": "*",
    "Condition": {
      "StringEquals": {"s3:ResourceAccount": "${aws:PrincipalAccount}"}
    }
  }]
}
```

**Require MFA for console actions:**
```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "DenyWithoutMFA",
    "Effect": "Deny",
    "Action": "*",
    "Resource": "*",
    "Condition": {
      "BoolIfExists": {"aws:MultiFactorAuthPresent": "false"}
    }
  }]
}
```

### AWS Control Tower

Control Tower automates the creation of a multi-account landing zone. It pre-provisions:
- Log Archive account (CloudTrail logs, Config logs)
- Audit account (read-only access for security)
- Guardrails (SCPs + Config rules) — mandatory (always on) and optional (can be enabled per OU)

Control Tower's Account Factory vends new accounts with baseline configuration already applied.

### Key terms

| Term | Definition |
|---|---|
| Management account | The payer account that owns the Organization; exempt from SCPs |
| OU (Organizational Unit) | A grouping of accounts; SCPs applied to an OU cascade to all nested accounts |
| SCP | A policy that defines the *maximum* permissions for accounts in an OU or the organization |
| Guardrail | A Control Tower term for a pre-built SCP or Config rule |
| Landing zone | A Control Tower-managed multi-account baseline (management + log archive + audit accounts) |
| Consolidated billing | All member account charges roll up to the management account for a single invoice |

## 5. Architecture and working principles

```mermaid
%% C17-D03 — reference: Brewbase AWS organisation and OU layout showing management account, Workloads OU, Production/Development sub-OUs
flowchart TD
    Root["Root\n(FullAWSAccess SCP)"]
    MgmtAcct["Management Account\n(billing, audit)"]
    SecurityOU["OU: Security"]
    InfraOU["OU: Infrastructure"]
    WorkloadsOU["OU: Workloads\nSCP: DenyOutsideRegions\nSCP: DenyPublicS3"]
    ProdOU["OU: Production\nSCP: DenyDirectConsoleAccess"]
    DevOU["OU: Development"]
    ProdAcct["Brewbase Production\nAccount"]
    DevAcct["Brewbase Development\nAccount"]

    Root --> MgmtAcct
    Root --> SecurityOU
    Root --> InfraOU
    Root --> WorkloadsOU
    WorkloadsOU --> ProdOU
    WorkloadsOU --> DevOU
    ProdOU --> ProdAcct
    DevOU --> DevAcct
```

## 6. Real-world engineering examples

**Region lockdown**: Brewbase's compliance requirement is that all data stays in `ap-south-1` (Mumbai) or `ap-southeast-1` (Singapore, DR only). An SCP attached to the Workloads OU denies all API actions outside these two regions (excluding global services: IAM, STS, CloudFront, Route 53, Support). This prevents developers from accidentally deploying resources to `us-east-1` by clicking through the console without noticing the region selector.

**Production change control**: the Production OU has an SCP that denies `ec2:RunInstances`, `rds:CreateDBInstance`, `ecs:CreateService`, and `cloudformation:CreateStack` without the condition tag `aws:RequestTag/approved-by: change-management`. All production deployments must come from CodePipeline (which assumes a cross-account role that sets the tag), not from direct console or CLI access.

## 7. Technical demonstration

```bash
# 1. List the organization structure
aws organizations describe-organization \
  --profile brewbase-lab

# 2. List all OUs under Root
ROOT_ID=$(aws organizations list-roots \
  --query 'Roots[0].Id' --output text --profile brewbase-lab)

aws organizations list-organizational-units-for-parent \
  --parent-id $ROOT_ID \
  --query 'OrganizationalUnits[*].{Name:Name,Id:Id}' \
  --profile brewbase-lab

# 3. Create the Workloads OU
WORKLOADS_OU=$(aws organizations create-organizational-unit \
  --parent-id $ROOT_ID \
  --name Workloads \
  --query 'OrganizationalUnit.Id' --output text \
  --profile brewbase-lab)

# 4. Create a deny-outside-regions SCP
POLICY_ID=$(aws organizations create-policy \
  --name DenyOutsideApprovedRegions \
  --description "Deny all actions outside ap-south-1 and ap-southeast-1" \
  --type SERVICE_CONTROL_POLICY \
  --content file://scp-deny-regions.json \
  --query 'Policy.PolicySummary.Id' --output text \
  --profile brewbase-lab)

# 5. Attach SCP to Workloads OU
aws organizations attach-policy \
  --policy-id $POLICY_ID \
  --target-id $WORKLOADS_OU \
  --profile brewbase-lab

# 6. List SCPs on an account to see effective policies
aws organizations list-policies-for-target \
  --target-id $WORKLOADS_OU \
  --filter SERVICE_CONTROL_POLICY \
  --query 'Policies[*].{Name:Name,Id:Id}' \
  --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB29 — AWS Organizations and SCPs](../labs/LAB29_Organizations_and_SCPs/README.md) for the full instructions.

## 9. Common mistakes and troubleshooting
- **Attaching an SCP that denies all actions to a child account without leaving any allow**: SCPs use implicit allow via `FullAWSAccess` at the Root. If you detach `FullAWSAccess` and attach a custom SCP with no Allow statements, all actions are denied. Always keep an Allow statement or rely on the inherited `FullAWSAccess` SCP from the root.
- **Forgetting to exclude global services from region-lock SCPs**: IAM, STS, CloudFront, Route 53, ACM (us-east-1), Budgets, and Support are global services that do not have a region. If your deny-outside-region SCP uses `NotAction` with an action allowlist, make sure all global services are in the `NotAction` list.
- **Applying deny SCPs to the Management account**: by default, the Management account is *not* subject to SCPs. SCPs on the Root or on the Management account's OU do not restrict the Management account. Use this deliberately — the management account should have minimal resources and minimal human access.
- **Confusing SCP and IAM boundary**: an SCP attached to an OU does not appear in `aws iam simulate-principal-policy` output. Use `aws accessanalyzer` or `aws organizations` to validate effective SCP coverage.

## 10. Best practices

- **Deny by default at Root; allow in OUs**: the Root SCP should allow all actions (`FullAWSAccess`). Security guardrails should be deny SCPs applied to specific OUs. This makes it easy to reason about which restrictions apply to which accounts.
- **Never store resources in the management account**: the management account has elevated billing and organizational permissions. Use it only for Organizations management (account creation, SCP management, billing alerts). Do not deploy application workloads there.
- **Use AWS Control Tower for new organizations**: Control Tower's account factory, landing zone, and guardrails save weeks of setup. It creates the Log Archive and Audit accounts, enables CloudTrail and Config organization-wide, and applies 50+ mandatory guardrails automatically.
- **Tag accounts with the OU path**: apply resource tags like `account-type: production`, `team: brewbase` to all accounts at creation. These tags surface in Cost Explorer per-account filtering and make billing chargebacks easier.

## 11. Knowledge check

1. **What is the relationship between an SCP and an IAM policy in determining effective permissions?**

<details><summary>Answer</summary>
The effective permission is the intersection of what the SCP allows AND what the IAM policy allows. An SCP defines the *maximum* boundary — it cannot grant permissions, only restrict them. If an SCP denies an action, no IAM policy in that account can allow it, even the root user's implicit permissions. If an SCP allows an action but no IAM policy grants it, the action is still denied (IAM still requires an explicit allow).
</details>

2. **Can an SCP override an account root user? Can an SCP override an IAM administrator?**

<details><summary>Answer</summary>
Yes to both. SCPs apply to all IAM principals in the member account, including the root user. The root user of a member account cannot perform actions that the SCP denies. The exception is the Management (payer) account — it is *not* subject to SCPs. IAM administrators can grant permissions only up to what the SCP boundary allows; they cannot grant permissions the SCP denies.
</details>

3. **Why must global services (IAM, Route 53, CloudFront) be excluded from a region-lock SCP?**

<details><summary>Answer</summary>
Global services do not have a regional endpoint — their API calls go to `us-east-1` or use a global endpoint. The `aws:RequestedRegion` condition key returns no value (or `us-east-1`) for these services. If a region-lock SCP uses `Condition: StringNotEquals: aws:RequestedRegion: [ap-south-1]` and applies to `Action: *`, it will deny all IAM, Route 53, and CloudFront calls. Use `NotAction` to list global services as exceptions, or apply the condition only to specific resource-based service actions.
</details>

4. **What is an Organizational Unit (OU), and how do SCPs applied to an OU cascade?**

<details><summary>Answer</summary>
An OU is a logical grouping of AWS accounts within an Organization. OUs can be nested. An SCP attached to an OU applies to every account within that OU and every account in nested OUs, recursively. For example, an SCP on the Workloads OU applies to both the Production sub-OU and the Development sub-OU, and to all accounts inside them. This enables hierarchical governance without attaching the same SCP to every account individually.
</details>

5. **What is AWS Control Tower, and what does it provision automatically?**

<details><summary>Answer</summary>
Control Tower is an AWS service that sets up a multi-account landing zone following best practices. It automatically provisions: (1) a Management account structure with a Log Archive account (CloudTrail and Config logs aggregated here) and an Audit account (read-only cross-account access for security); (2) organization-wide CloudTrail and AWS Config enabled in all regions; (3) mandatory guardrails (SCPs + Config rules) for security baseline; (4) an Account Factory (Service Catalog product) for vending new accounts with baseline configuration applied.
</details>

6. **What is consolidated billing, and what is a key benefit for cost management?**

<details><summary>Answer</summary>
Consolidated billing rolls all member accounts' charges into a single invoice paid by the Management account. The key cost benefit is **volume discounts**: usage tiers for EC2, S3, and data transfer are aggregated across all accounts. For example, if the Production account uses 40 TB of S3 and the Development account uses 15 TB, the combined 55 TB earns the lower per-GB rate that neither account would qualify for alone. Savings Plans and Reserved Instances purchased in one account also apply across the organization.
</details>

7. **How do you verify which SCPs are effective for a specific account?**

<details><summary>Answer</summary>
(1) `aws organizations list-policies-for-target --target-id <ACCOUNT_ID> --filter SERVICE_CONTROL_POLICY` lists SCPs directly attached to the account; (2) `aws organizations list-parents --child-id <ACCOUNT_ID>` traces the OU hierarchy — repeat for each parent to get all inherited SCPs; (3) AWS IAM Access Analyzer does not evaluate SCPs natively; use the Organizations console's "Effective policies" view for a combined view.
</details>

8. **What is the difference between a mandatory guardrail and an optional guardrail in Control Tower?**

<details><summary>Answer</summary>
Mandatory guardrails are always enabled and cannot be disabled in any Control Tower-managed OU. They enforce critical security baselines (e.g., "Disallow changes to CloudTrail", "Disallow deletion of Log Archive S3 bucket"). Optional guardrails can be enabled or disabled per OU by the account administrator. They cover additional best practices (e.g., "Disallow public RDS instances", "Require MFA for root user"). Strongly recommended guardrails are optional but marked as high-priority.
</details>

## 12. Practical assignment

1. List your organization structure and identify the Root ID and OU IDs
2. Create a Workloads OU and a Production sub-OU
3. Write a region-lock SCP that denies actions outside `ap-south-1` and `ap-southeast-1`, excluding global services
4. Attach the SCP to the Workloads OU and verify it appears in the policies for a member account
5. Write an SCP that denies `s3:PutBucketPublicAccessBlock` with `BlockPublicAcls: false` to enforce S3 public access blocks

## 13. Lesson summary

- Organizations structure: Root → OUs → Accounts; SCPs on an OU cascade to all nested accounts
- SCPs are a maximum boundary, not a grant; effective permission = IAM policy ∩ SCP
- SCPs apply to all principals including root; Management account is exempt
- Global services (IAM, STS, Route 53, CloudFront) must be excluded from region-lock SCPs
- Control Tower automates landing zone, mandatory guardrails, and Account Factory for new accounts

## 14. Further learning

- [AWS Organizations User Guide](https://docs.aws.amazon.com/organizations/latest/userguide/)
- [Service Control Policies](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps.html)
- [AWS Control Tower](https://docs.aws.amazon.com/controltower/latest/userguide/)
- [SCP examples](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps_examples.html)
