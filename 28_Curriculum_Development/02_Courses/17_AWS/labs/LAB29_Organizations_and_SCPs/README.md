# LAB29 — AWS Organizations and SCPs

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** $0.00 — Organizations and SCPs have no cost.  
**Estimated time:** ~60 minutes  
**broken_start:** true — the lab starts with an SCP that uses `Action: "*"` instead of `NotAction: [global services]` for the region lock. Students must diagnose why IAM API calls are being denied in the member account and fix the SCP.

## Objective

Diagnose a misconfigured region-lock SCP that is blocking IAM API calls, fix it using `NotAction` to exclude global services, then create an OU hierarchy for Brewbase.

## Prerequisites

- Access to an AWS Organization (management account)
- `brewbase-lab` CLI profile with Organizations administrator access

## Broken start — diagnose the issue

The lab starts with the following SCP attached to the Workloads OU:

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Deny",
    "Action": "*",
    "Resource": "*",
    "Condition": {
      "StringNotEquals": {
        "aws:RequestedRegion": ["ap-south-1", "ap-southeast-1"]
      }
    }
  }]
}
```

**Symptom**: in the member account, running `aws iam list-users` or `aws sts get-caller-identity` returns `AccessDenied`.

**Task**: diagnose why IAM calls are denied and fix the SCP.

**Expected diagnosis**: IAM and STS are global services. Their API requests do not carry a region, so `aws:RequestedRegion` does not match `ap-south-1`, and the Deny applies. Fix: change `Action: "*"` to `NotAction: [iam:*, sts:*, cloudfront:*, route53:*, ...]` so global services are excluded from the region restriction.

## Steps

### Part A: Identify the broken SCP

```bash
# List SCPs on the Workloads OU
ROOT_ID=$(aws organizations list-roots \
  --query 'Roots[0].Id' --output text --profile brewbase-lab)

WORKLOADS_OU=$(aws organizations list-organizational-units-for-parent \
  --parent-id $ROOT_ID \
  --query "OrganizationalUnits[?Name=='Workloads'].Id" \
  --output text --profile brewbase-lab)

aws organizations list-policies-for-target \
  --target-id $WORKLOADS_OU \
  --filter SERVICE_CONTROL_POLICY \
  --profile brewbase-lab

# Get the SCP content
POLICY_ID="p-xxxx"  # from above
aws organizations describe-policy \
  --policy-id $POLICY_ID \
  --query 'Policy.Content' \
  --output text \
  --profile brewbase-lab
```

### Part B: Fix the SCP

```bash
# Write the corrected SCP
cat > scp-deny-regions-fixed.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "DenyOutsideApprovedRegions",
    "Effect": "Deny",
    "NotAction": [
      "iam:*", "sts:*", "cloudfront:*",
      "route53:*", "route53domains:*",
      "support:*", "trustedadvisor:*",
      "health:*", "budgets:*", "ce:*", "account:*"
    ],
    "Resource": "*",
    "Condition": {
      "StringNotEquals": {
        "aws:RequestedRegion": ["ap-south-1", "ap-southeast-1"]
      }
    }
  }]
}
EOF

# Update the policy with the fixed content
aws organizations update-policy \
  --policy-id $POLICY_ID \
  --content file://scp-deny-regions-fixed.json \
  --profile brewbase-lab

echo "SCP updated"
```

### Part C: Verify the fix

```bash
# In the member account, test that IAM calls work now
aws iam list-users --profile brewbase-lab
# Expected: success (no AccessDenied)

# Test that creating resources in a blocked region is still denied
aws ec2 describe-instances --region us-east-1 --profile brewbase-lab
# Expected: AccessDenied (us-east-1 is not in the allow list)
```

### Part D: Create OU hierarchy for Brewbase

```bash
# Create Production and Development sub-OUs under Workloads
PROD_OU=$(aws organizations create-organizational-unit \
  --parent-id $WORKLOADS_OU --name Production \
  --query 'OrganizationalUnit.Id' --output text \
  --profile brewbase-lab)

DEV_OU=$(aws organizations create-organizational-unit \
  --parent-id $WORKLOADS_OU --name Development \
  --query 'OrganizationalUnit.Id' --output text \
  --profile brewbase-lab)

echo "Production OU: $PROD_OU"
echo "Development OU: $DEV_OU"

# Move the Brewbase production account to the Production OU
PROD_ACCOUNT_ID="123456789012"  # replace with actual production account ID
aws organizations move-account \
  --account-id $PROD_ACCOUNT_ID \
  --source-parent-id $WORKLOADS_OU \
  --destination-parent-id $PROD_OU \
  --profile brewbase-lab
```

## Validation

Success criteria:
- `aws iam list-users` in the member account returns successfully (not AccessDenied)
- `aws ec2 describe-instances --region us-east-1` in the member account returns AccessDenied
- Production and Development sub-OUs exist under the Workloads OU

## Cleanup

```bash
# Move account back to Workloads OU before deleting sub-OUs
aws organizations move-account \
  --account-id $PROD_ACCOUNT_ID \
  --source-parent-id $PROD_OU \
  --destination-parent-id $WORKLOADS_OU \
  --profile brewbase-lab

aws organizations delete-organizational-unit --organizational-unit-id $PROD_OU --profile brewbase-lab
aws organizations delete-organizational-unit --organizational-unit-id $DEV_OU --profile brewbase-lab
# The SCP update stays (it's correct now)
echo "Cleanup complete"
```
