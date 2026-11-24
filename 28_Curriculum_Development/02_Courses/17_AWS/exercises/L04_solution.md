# C17-L04 — Many accounts: Organizations, SCPs and landing zones: Practical Assignment Solution

## Step 1: Brewbase OU structure diagram

```
Root (management account)
├── Security OU
│   ├── security-tools account  → GuardDuty delegated admin, Security Hub, Inspector
│   └── log-archive account     → Org CloudTrail trail, VPC flow logs
├── Infrastructure OU
│   └── shared-services account → Transit Gateway, Route 53 Resolver, shared ECR
├── Workloads OU
│   ├── staging account
│   └── prod account
└── Sandbox OU
    └── dev-* accounts (one per engineer, via Account Factory)
```

## Step 2: SCP JSON files

### (a) Deny disabling CloudTrail and GuardDuty

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "ProtectCloudTrail",
      "Effect": "Deny",
      "Action": ["cloudtrail:DeleteTrail","cloudtrail:StopLogging","cloudtrail:UpdateTrail","cloudtrail:DeleteEventDataStore"],
      "Resource": "*"
    },
    {
      "Sid": "ProtectGuardDuty",
      "Effect": "Deny",
      "Action": ["guardduty:DeleteDetector","guardduty:DisassociateFromMasterAccount","guardduty:DisassociateMembers","guardduty:StopMonitoringMembers"],
      "Resource": "*"
    }
  ]
}
```

### (b) Deny leaving the organisation

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "PreventLeavingOrganization",
    "Effect": "Deny",
    "Action": "organizations:LeaveOrganization",
    "Resource": "*"
  }]
}
```

### (c) Deny actions outside approved regions (correctly using NotAction)

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "DenyOutsideApprovedRegions",
    "Effect": "Deny",
    "NotAction": [
      "iam:*","sts:*","organizations:*","support:*","trustedadvisor:*",
      "route53:*","cloudfront:*","wafv2:*","shield:*","acm:*",
      "account:*","billing:*","budgets:*","ce:*","cur:*"
    ],
    "Resource": "*",
    "Condition": {
      "StringNotEquals": {
        "aws:RequestedRegion": ["ap-south-1","us-east-1"]
      }
    }
  }]
}
```

## Step 3: Validate each SCP

```bash
aws accessanalyzer validate-policy \
  --policy-document file:///tmp/scp-protect-audit.json \
  --policy-type SERVICE_CONTROL_POLICY

aws accessanalyzer validate-policy \
  --policy-document file:///tmp/scp-leave-org.json \
  --policy-type SERVICE_CONTROL_POLICY

aws accessanalyzer validate-policy \
  --policy-document file:///tmp/scp-region-lock.json \
  --policy-type SERVICE_CONTROL_POLICY
# Expected for all three: {"findings": []}
```

## Step 4: OU attachment reasoning

- SCP (a) **protect audit**: attach at Root — must protect all accounts including Security and Infrastructure OUs; the management account is exempt but that is acceptable since only org admins access it
- SCP (b) **deny leave org**: attach at Root — applies to every member account; no exception needed
- SCP (c) **region lock**: attach at Workloads OU and Sandbox OU — the Security and Infrastructure OUs may legitimately use global services or multiple regions for resilience; the management account is exempt by default

## Step 5: Hand-built vs Control Tower

**Hand-built approach**: Flexible and educational. Requires writing and testing SCPs manually, managing account provisioning by hand, and ensuring each new account gets the right OU placement and baseline configuration. Risk of mistakes on each new account. No ongoing AWS-managed maintenance of guardrail correctness.

**Control Tower**: Automates OU creation, account provisioning (Account Factory), baseline logging, and applies tested AWS-maintained guardrails. Reduces setup from days to hours. Ongoing AWS updates keep guardrails current with new services and regions. However, Control Tower creates an Organization (upgrading Free plan accounts) and enforces its own opinionated structure — teams with existing custom structures may find the migration complex.
