---
id: C17-L04
title: "Many accounts: Organizations, SCPs and landing zones"
course: C17
module: C17-M1
lesson_number: 4
status: draft
validated_on: null
level: intermediate
type: mixed
estimated_minutes: 120
---

## 1. Lesson introduction

A single AWS account is fine for a lab, but Brewbase in production needs isolation between environments, separate billing visibility, and guardrails that even an account administrator cannot remove. AWS Organizations provides all of this: a hierarchy of accounts grouped into Organizational Units (OUs), with Service Control Policies (SCPs) that restrict what any member account can do regardless of IAM policies inside it.

This lesson covers the multi-account model from the account structure design through SCP writing and validation. You will design a Brewbase OU structure on paper, write SCPs that enforce required controls (region lock, audit protection, anti-exfiltration), and validate them with Access Analyzer — all without creating an actual organization (which would upgrade a Free plan account and forfeit credits).

## 2. Prerequisites

- Completed C17-L02 (IAM policy grammar, evaluation logic)
- Completed C17-L01 (AWS account concepts)

## 3. Learning objectives

- Design an OU and account structure for Brewbase (security, log archive, shared services, workloads by environment)
- Write service control policies that restrict regions, protect audit logging and prevent leaving the organisation
- Explain how SCPs and resource control policies limit, but never grant, permissions
- Compare a hand-built organisation with a Control Tower landing zone

## 4. Conceptual explanation

### AWS Organizations structure

An AWS Organization has one **management account** (also called the payer account) and any number of **member accounts**. Accounts are grouped into **Organizational Units (OUs)** that form a tree rooted at the management account.

Brewbase OU structure design:
```
Root
├── Security OU
│   ├── security-tools account  (GuardDuty, Security Hub, Inspector)
│   └── log-archive account     (CloudTrail, VPC flow logs, S3 access logs)
├── Infrastructure OU
│   └── shared-services account (transit gateway, shared DNS, ECR)
├── Workloads OU
│   ├── staging account
│   └── prod account
└── Sandbox OU
    └── dev-* accounts          (individual developer sandboxes)
```

### Service Control Policies (SCPs)

SCPs are attached to OUs or accounts and restrict the maximum permissions available in those accounts. They **never grant** — they can only limit. If an SCP allows `s3:*` but the IAM policy allows nothing, the action is still denied. If the IAM policy allows `s3:*` but the SCP allows only `s3:GetObject`, only `s3:GetObject` is allowed.

Resource Control Policies (RCPs) are a newer type that restricts what resources can do, applying to resource-based policies in member accounts.

**Key SCP patterns**:

1. **Allowed regions**: Deny all actions outside approved regions (reduces blast radius)
2. **Protect audit trail**: Deny disabling CloudTrail or GuardDuty
3. **Prevent leaving organisation**: Deny `organizations:LeaveOrganization`
4. **Require tags**: Deny resource creation without required tags (enforced via tag policies, not SCPs)

Example region restriction SCP:
```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "DenyOutsideApprovedRegions",
    "Effect": "Deny",
    "NotAction": [
      "iam:*", "sts:*", "organizations:*",
      "support:*", "trustedadvisor:*",
      "route53:*", "cloudfront:*", "wafv2:*",
      "shield:*", "acm:*"
    ],
    "Resource": "*",
    "Condition": {
      "StringNotEquals": {
        "aws:RequestedRegion": ["ap-south-1", "us-east-1"]
      }
    }
  }]
}
```

Note the `NotAction` list: global services like IAM, STS, Route 53, and CloudFront are not region-scoped — they would be denied by a region restriction that uses `Action: "*"`. Always exclude global services from region SCPs.

### Consolidated billing

In an Organization, all member accounts' usage flows through the management account's bill. Free plan credits are account-specific — joining an Organisation as a Free plan account upgrades it to the Paid plan, forfeiting credits. This is a critical warning for lab learners.

### Control Tower landing zone

AWS Control Tower automates the creation of a well-architected multi-account environment (the "landing zone"). It creates the management account structure, enables SSO, deploys baseline SCPs, sets up centralised logging, and provides an Account Factory for provisioning new accounts with guardrails pre-applied. For Brewbase production, Control Tower provides a faster path to a compliant baseline than building it manually.

### Key terms

| Term | Definition |
|---|---|
| Management account | The account that creates and manages the AWS Organization; has billing authority |
| Organizational Unit (OU) | A grouping of accounts in the organization hierarchy for policy application |
| SCP | Service Control Policy — an organization policy that limits what can be allowed in member accounts |
| RCP | Resource Control Policy — restricts what resource-based policies can allow in member accounts |
| Consolidated billing | All member account spend flows through the management account's invoice |
| Control Tower | AWS-managed service that automates multi-account landing zone setup |
| Account Factory | A Control Tower feature that provisions new accounts with guardrails pre-applied |
| `organizations:LeaveOrganization` | An API action that removes an account from the org; SCPs typically deny this in all member accounts |
| Tag policy | An Organization policy that enforces tag key/value consistency across accounts |

## 5. Architecture and working principles

```mermaid
%% C17-D03 — Brewbase AWS organisation and OU layout
graph TD
    ROOT["Root\n(management account)"]

    ROOT --> SEC["Security OU"]
    ROOT --> INFRA["Infrastructure OU"]
    ROOT --> WORK["Workloads OU"]
    ROOT --> SAND["Sandbox OU"]

    SEC --> SECTOOL["security-tools\naccount"]
    SEC --> LOGAR["log-archive\naccount"]

    INFRA --> SHARED["shared-services\naccount"]

    WORK --> STAGING["staging\naccount"]
    WORK --> PROD["prod\naccount"]

    SAND --> DEV["dev-* accounts\n(individual)"]

    subgraph SCPs["SCPs applied at Root"]
        S1["Deny LeaveOrganization"]
        S2["Deny disable CloudTrail/GuardDuty"]
    end

    subgraph WorkSCPs["SCPs at Workloads OU"]
        W1["Deny outside ap-south-1, us-east-1"]
        W2["Require Project tag on resources"]
    end

    ROOT --- SCPs
    WORK --- WorkSCPs
```

## 6. Real-world engineering examples

**Region lock preventing accidental drift**: A developer accidentally configures a CloudFormation stack to deploy in `us-west-2`. Without a region SCP, the deployment succeeds and the team now has resources in an unmonitored, non-compliant region. With the region SCP, the deployment fails at CloudFormation with an `AccessDenied` error that immediately shows the SCP is enforcing the region restriction.

**Audit log protection**: An incident responder discovers that an attacker who compromised a developer account's credentials tried to run `cloudtrail:DeleteTrail` to cover their tracks. The SCP denied the action, preserving the audit trail. The CloudTrail logs showed every API call the attacker made, enabling full forensic reconstruction.

**Control Tower reducing landing zone time**: Building a compliant multi-account structure manually takes 2-3 weeks of infrastructure work. Control Tower reduces this to 1-2 days and applies tested, AWS-maintained guardrails rather than custom-written SCPs that may have gaps.

## 7. Technical demonstration

```bash
# Validate SCPs without creating an organization using Access Analyzer

# Region restriction SCP
cat > /tmp/region-restrict.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "DenyOutsideApprovedRegions",
    "Effect": "Deny",
    "NotAction": ["iam:*","sts:*","organizations:*","support:*","route53:*","cloudfront:*","acm:*"],
    "Resource": "*",
    "Condition": {
      "StringNotEquals": {"aws:RequestedRegion": ["ap-south-1","us-east-1"]}
    }
  }]
}
EOF

aws accessanalyzer validate-policy \
  --policy-document file:///tmp/region-restrict.json \
  --policy-type SERVICE_CONTROL_POLICY

# Protect audit services SCP
cat > /tmp/protect-audit.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "ProtectCloudTrail",
      "Effect": "Deny",
      "Action": ["cloudtrail:DeleteTrail","cloudtrail:StopLogging","cloudtrail:UpdateTrail"],
      "Resource": "*"
    },
    {
      "Sid": "ProtectGuardDuty",
      "Effect": "Deny",
      "Action": ["guardduty:DeleteDetector","guardduty:DisassociateFromMasterAccount"],
      "Resource": "*"
    },
    {
      "Sid": "PreventLeavingOrg",
      "Effect": "Deny",
      "Action": "organizations:LeaveOrganization",
      "Resource": "*"
    }
  ]
}
EOF

aws accessanalyzer validate-policy \
  --policy-document file:///tmp/protect-audit.json \
  --policy-type SERVICE_CONTROL_POLICY
```

## 8. Hands-on lab

See [LAB04 — Write and validate guardrail policies without creating an organisation](../labs/LAB04_Write_and_validate_guardrail_policies_without_creating_an_organisation/README.md) for the full instructions.

Lab summary:
- Design the Brewbase OU structure as a written diagram
- Write three SCPs: allowed regions, deny disabling CloudTrail/GuardDuty, deny leaving the organisation
- Validate each SCP with `aws accessanalyzer validate-policy --policy-type SERVICE_CONTROL_POLICY`
- Predict each SCP's effect on the C17-LAB02 roles and verify with the simulator
- Success: zero validation errors and correct predictions for the provided request list

## 9. Common mistakes and troubleshooting
- **Forgetting global services in region SCPs**: SCPs that use `Action: "*"` with a region condition will block IAM, STS, Route 53, and CloudFront — all of which are global and not region-scoped. Always use `NotAction` with the global service list.
- **Applying SCPs to the management account**: SCPs do not apply to the management account. Administrative actions in the management account are not restricted by SCPs; this is why the management account should be used only for organizational management, not for running workloads.
- **Thinking SCPs grant permissions**: SCPs can only restrict. If an SCP allows `s3:*` but the account has no IAM policy granting S3 access, nothing is allowed. SCPs remove permissions from the maximum available; they do not add.
- **Joining an Organization on a Free plan account**: Joining an Organization (or enabling IAM Identity Center or Control Tower, which create organizations) upgrades the Free plan account to Paid and forfeits credits. Never do this in a Free plan lab account.
- **Applying a Deny-All SCP without exceptions**: A `Deny: *` SCP with no exceptions locks out everyone including AWS support. Always include an exception for the management account or specific emergency roles.
- **Forgetting OU inheritance**: An SCP applied to a parent OU applies to all child OUs and accounts. Test SCPs on a sandbox account before applying them to production OUs.

## 10. Best practices

- **Keep the management account empty**: Run no workloads in the management account. Use it only for organizational management and billing.
- **Apply strict SCPs at the root; relaxed ones at child OUs**: Root SCPs apply everywhere. Apply the most restrictive controls (leave org, audit protection) at root; apply environment-specific controls (region restriction, service allow-lists) at OU level.
- **Validate SCPs with Access Analyzer before attaching**: The `SERVICE_CONTROL_POLICY` policy type validation catches errors like missing global service exceptions in region SCPs before they lock out accounts.
- **Use Control Tower for new multi-account setups**: Control Tower's guardrails are tested and maintained by AWS. Custom SCPs require ongoing maintenance as new services and regions are added.
- **Document every SCP with a business justification**: SCPs can be hard to debug. A `Description` on each SCP and a `Sid` on each statement with the reason (e.g. `ProtectCloudTrailForComplianceAudit`) makes incident response much faster.
- **Test region SCPs with a non-production account first**: A region SCP that blocks global services will immediately break IAM operations in affected accounts. Test in a sandbox account with a single trusted engineer before applying to production.

## 11. Knowledge check

1. **Brewbase's staging account has an IAM role with `s3:*` permission. The parent OU has an SCP that allows only `s3:GetObject` and `s3:ListBucket`. What can the role actually do in the staging account?**

<details><summary>Answer</summary>
Only `s3:GetObject` and `s3:ListBucket`. SCPs restrict what can be allowed — the effective permission is the intersection of the SCP and the IAM policy. Even though the IAM role allows `s3:*`, the SCP limits it to the two listed actions.
</details>

2. **You attach a region restriction SCP to the Workloads OU that uses `"Action": "*"` with a region condition denying outside `ap-south-1`. A developer in the prod account tries to run `aws iam create-role`. What happens and why?**

<details><summary>Answer</summary>
The action is denied. IAM is a global service and not region-scoped. The SCP's region condition applies to `iam:*` because `Action: "*"` includes all IAM actions. The SCP incorrectly includes global services. The fix is to use `NotAction` with global services listed: `iam:*`, `sts:*`, `organizations:*`, `route53:*`, `cloudfront:*`, `acm:*`, etc.
</details>

3. **A developer in a member account runs `aws cloudtrail delete-trail --name brewbase-trail`. The root OU has an SCP with `"Effect": "Deny", "Action": "cloudtrail:DeleteTrail"`. Who can override this deny?**

<details><summary>Answer</summary>
Nobody in the member account can override a Deny in an SCP — not even account root users, administrators, or users with AdministratorAccess. The only entity that can remove the SCP is the management account administrator who manages the organization. This is precisely why audit-protection SCPs are attached at the root OU — they are genuinely immutable from within member accounts.
</details>

4. **What is the difference between a Service Control Policy (SCP) and an IAM permissions boundary?**

<details><summary>Answer</summary>
Both restrict the maximum permissions available, but they operate at different scopes. A permissions boundary is attached to a specific IAM user or role within a single account and restricts only that identity's effective permissions. An SCP is attached to an OU or account in an AWS Organization and restricts the maximum permissions available to ALL identities in all affected accounts. SCPs affect the account as a whole; permissions boundaries affect individual identities.
</details>

5. **Why should the management account not be used to run Brewbase workloads?**

<details><summary>Answer</summary>
SCPs do not apply to the management account — no SCP can restrict what the management account can do. If a workload running in the management account is compromised, the attacker has access to the full power of the management account including organizational controls, consolidated billing, and the ability to modify or remove SCPs from all member accounts. The management account should be treated like the root user: used only for organizational management with extremely limited access and comprehensive audit logging.
</details>

6. **You join a Free plan AWS account to an AWS Organization to enable IAM Identity Center. What happens to your Free plan credits?**

<details><summary>Answer</summary>
Joining an AWS Organization upgrades the Free plan account to the Paid plan and forfeits any remaining Free plan credits. Free plan credits are not transferable to the Paid plan. All future usage is billed at Paid plan rates. This is why C17 labs avoid creating organizations in Free plan accounts — use `aws accessanalyzer validate-policy` to validate SCPs without actually creating an organization.
</details>

7. **What is Control Tower's Account Factory and when would Brewbase use it?**

<details><summary>Answer</summary>
Account Factory is a Control Tower feature that provisions new AWS accounts with the organization's baseline configuration automatically applied: proper OU placement, SSO access, logging enabled, and guardrails (SCPs) active from the first moment. Brewbase would use Account Factory when a new developer needs a sandbox account or when deploying a new environment (e.g. a new regional deployment). Instead of manually creating an account and running setup scripts, Account Factory creates a fully configured account in about 30 minutes.
</details>

8. **A tag policy requires the tag `Project=brewbase` on all EC2 instances. A developer launches an instance without the tag. Is the launch denied?**

<details><summary>Answer</summary>
No — tag policies enforce tag consistency but do not deny resource creation by default. A tag policy reports non-compliant resources and can be configured to prevent tag editing to remove required tags, but the launch itself is not automatically blocked. To block resource creation without required tags, you need an SCP or IAM condition that checks `aws:RequestTag/Project` in the request. Tag policies and SCPs serve complementary purposes.
</details>

## 12. Practical assignment

1. Draw the Brewbase OU structure described in this lesson (management, Security, Infrastructure, Workloads with staging+prod, Sandbox).
2. Write three SCPs in JSON: (a) deny disabling CloudTrail and GuardDuty, (b) deny leaving the organisation, (c) deny all actions outside `ap-south-1` and `us-east-1` (use `NotAction` correctly).
3. Validate each SCP using `aws accessanalyzer validate-policy --policy-type SERVICE_CONTROL_POLICY`.
4. For each SCP, write one sentence explaining which OU it should be attached to and why.
5. Write a short paragraph comparing this hand-built approach to what Control Tower would provide.

## 13. Lesson summary

- AWS Organizations provides multi-account isolation with consolidated billing, OU-based policy application, and SCPs that restrict maximum permissions without granting any
- SCPs restrict — they never grant; effective permissions are the intersection of SCPs plus IAM policies; the management account is exempt from SCPs
- Region restriction SCPs must exclude global services (IAM, STS, Route 53, CloudFront) using `NotAction`, not `Action: "*"`
- Joining an Organization from a Free plan account upgrades it to the Paid plan and forfeits credits — validate SCPs with Access Analyzer without creating an org in lab accounts
- Control Tower provides a managed, pre-tested landing zone alternative to building multi-account structure manually

## 14. Further learning

- [AWS Organizations User Guide](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_introduction.html) — Management accounts, OUs, SCPs, and RCPs
- [Service Control Policy Examples](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps_examples.html) — AWS-provided SCP examples including region restriction and audit protection
- [AWS Control Tower documentation](https://docs.aws.amazon.com/controltower/latest/userguide/what-is-control-tower.html) — Landing zone concepts and Account Factory
- [AWS Security Reference Architecture](https://docs.aws.amazon.com/prescriptive-guidance/latest/security-reference-architecture/welcome.html) — Recommended multi-account structure including Security, Log Archive, and Shared Services accounts
- [AWS Organizations SCP evaluation](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps_evaluation.html) — How SCPs interact with IAM policy evaluation
