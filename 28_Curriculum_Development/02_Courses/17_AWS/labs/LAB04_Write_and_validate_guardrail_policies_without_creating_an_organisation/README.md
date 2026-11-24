# LAB04 — Write and validate guardrail policies without creating an organisation

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-free  
**Estimated cost:** No charge: Access Analyzer validate-policy is free. Creating an organisation is optional and upgrades a Free plan account to the Paid plan (credits are lost).  
**Estimated time:** ~40 minutes  

## Objective

Design the Brewbase OU structure as a diagram, write three SCPs (allowed regions, deny disabling CloudTrail/GuardDuty, deny leaving the organisation), validate them with `aws accessanalyzer validate-policy --policy-type SERVICE_CONTROL_POLICY`, and predict their effect on the C17-LAB02 roles.

## Prerequisites

- C17-LAB01 and C17-LAB02 completed
- `brewbase-lab` CLI profile configured

## Setup

No setup script needed. All work is local policy writing and validation.

## Steps

### Part A: Design the OU structure

1. Draw the Brewbase OU structure on paper or in a text file:
   - Root → Security OU (security-tools, log-archive), Infrastructure OU (shared-services), Workloads OU (staging, prod), Sandbox OU (dev-*)
   - Note which SCPs apply at which level and why

### Part B: Write and validate the SCPs

2. Write the region restriction SCP to a file:
```bash
cat > /tmp/scp-regions.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "DenyOutsideApprovedRegions",
    "Effect": "Deny",
    "NotAction": [
      "iam:*","sts:*","organizations:*","support:*","trustedadvisor:*",
      "route53:*","cloudfront:*","wafv2:*","shield:*","acm:*",
      "account:*","billing:*","budgets:*","ce:*"
    ],
    "Resource": "*",
    "Condition": {
      "StringNotEquals": {
        "aws:RequestedRegion": ["ap-south-1","us-east-1"]
      }
    }
  }]
}
EOF
aws accessanalyzer validate-policy \
  --policy-document file:///tmp/scp-regions.json \
  --policy-type SERVICE_CONTROL_POLICY \
  --profile brewbase-lab
```

3. Write and validate the audit protection SCP:
```bash
cat > /tmp/scp-audit.json << 'EOF'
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
    }
  ]
}
EOF
aws accessanalyzer validate-policy \
  --policy-document file:///tmp/scp-audit.json \
  --policy-type SERVICE_CONTROL_POLICY \
  --profile brewbase-lab
```

4. Write and validate the leave-org denial SCP:
```bash
cat > /tmp/scp-leave.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "PreventLeavingOrganization",
    "Effect": "Deny",
    "Action": "organizations:LeaveOrganization",
    "Resource": "*"
  }]
}
EOF
aws accessanalyzer validate-policy \
  --policy-document file:///tmp/scp-leave.json \
  --policy-type SERVICE_CONTROL_POLICY \
  --profile brewbase-lab
```

### Part C: Predict and document SCP effects on C17-LAB02 roles

5. For each SCP, predict the effect on the roles from C17-LAB02 (`brewbase-developer`, `brewbase-readonly`, `brewbase-admin`):

   **Region SCP applied to Workloads OU**:
   - `ec2:DescribeInstances` from `ap-south-1`: **Allowed** (in the approved region list)
   - `ec2:DescribeInstances` from `eu-west-1`: **Denied** (outside approved regions)
   - `iam:CreateRole` from any region: **Allowed** (IAM is in the NotAction list)

   **Audit protection SCP applied to Root**:
   - `cloudtrail:DeleteTrail` by `brewbase-admin`: **Denied** (even though the admin role has AdministratorAccess)
   - `ec2:TerminateInstances` by `brewbase-admin`: Not affected by this SCP

   **Leave-org SCP applied to Root**:
   - `organizations:LeaveOrganization` by any principal: **Denied** in all member accounts

6. Record your predictions in a table:

| Role | Action | Region | With SCP applied | Reason |
|---|---|---|---|---|
| brewbase-admin | ec2:DescribeInstances | ap-south-1 | Allowed | In approved regions |
| brewbase-admin | ec2:DescribeInstances | eu-west-1 | Denied | Outside approved regions |
| brewbase-admin | cloudtrail:DeleteTrail | ap-south-1 | Denied | Audit SCP deny |
| brewbase-developer | iam:CreateRole | ap-south-1 | Allowed (if IAM perms exist) | IAM in NotAction list |

### Part D: Optional — Attach to a test OU (Paid plan accounts only)

7. If you have a Paid plan account with an Organization:
```bash
# List your OUs
aws organizations list-organizational-units-for-parent \
  --parent-id r-xxxx   # replace with your root ID
  --profile brewbase-lab

# Attach an SCP to a test OU
aws organizations create-policy \
  --content file:///tmp/scp-leave.json \
  --name "DenyLeaveOrganization" \
  --type SERVICE_CONTROL_POLICY \
  --profile brewbase-lab

# Attach to sandbox OU
aws organizations attach-policy \
  --policy-id p-xxxx \
  --target-id ou-xxxx \
  --profile brewbase-lab
```

## Validation

Success criteria:
- All three `validate-policy` calls return `{"findings": []}` (zero validation errors)
- Prediction table is complete with reasons for each entry
- Region SCP correctly uses `NotAction` (not `Action: "*"`)

## Cleanup

This lab creates no AWS resources (unless you completed the optional Step 7). If you created an Organization policy in Step 7:
```bash
aws organizations detach-policy --policy-id p-xxxx --target-id ou-xxxx --profile brewbase-lab
aws organizations delete-policy --policy-id p-xxxx --profile brewbase-lab
```

## Stretch goals (optional)

1. Add a fourth SCP that requires the `Project=brewbase` tag on EC2 instances using `aws:RequestTag/Project` in the condition. Validate it and explain why it must be an IAM condition rather than a tag policy to actually deny the launch.
2. Research AWS Control Tower's mandatory and strongly recommended guardrails. Identify which guardrails correspond to the SCPs you wrote in this lab.
