# L29 Practical Assignment — Solution

**C17-L29 — AWS Organizations and SCPs**

---

## Task 1: List organization structure

```bash
# Describe the organization
aws organizations describe-organization \
  --query 'Organization.{Id:Id,MasterAccountId:MasterAccountId,FeatureSet:FeatureSet}' \
  --profile brewbase-lab

# Get Root ID
ROOT_ID=$(aws organizations list-roots \
  --query 'Roots[0].Id' --output text \
  --profile brewbase-lab)
echo "Root ID: $ROOT_ID"

# List top-level OUs
aws organizations list-organizational-units-for-parent \
  --parent-id $ROOT_ID \
  --query 'OrganizationalUnits[*].{Name:Name,Id:Id}' \
  --output table \
  --profile brewbase-lab
```

---

## Task 2: Create Workloads OU and Production sub-OU

```bash
# Create Workloads OU under Root
WORKLOADS_OU=$(aws organizations create-organizational-unit \
  --parent-id $ROOT_ID \
  --name Workloads \
  --query 'OrganizationalUnit.Id' --output text \
  --profile brewbase-lab)
echo "Workloads OU: $WORKLOADS_OU"

# Create Production sub-OU under Workloads
PROD_OU=$(aws organizations create-organizational-unit \
  --parent-id $WORKLOADS_OU \
  --name Production \
  --query 'OrganizationalUnit.Id' --output text \
  --profile brewbase-lab)
echo "Production OU: $PROD_OU"
```

---

## Task 3: Region-lock SCP

```json
// scp-deny-regions.json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "DenyOutsideApprovedRegions",
    "Effect": "Deny",
    "NotAction": [
      "iam:*",
      "sts:*",
      "cloudfront:*",
      "route53:*",
      "route53domains:*",
      "support:*",
      "trustedadvisor:*",
      "health:*",
      "budgets:*",
      "ce:*",
      "account:*"
    ],
    "Resource": "*",
    "Condition": {
      "StringNotEquals": {
        "aws:RequestedRegion": [
          "ap-south-1",
          "ap-southeast-1"
        ]
      }
    }
  }]
}
```

```bash
REGION_POLICY_ID=$(aws organizations create-policy \
  --name DenyOutsideApprovedRegions \
  --description "Deny all non-global actions outside ap-south-1 and ap-southeast-1" \
  --type SERVICE_CONTROL_POLICY \
  --content file://scp-deny-regions.json \
  --query 'Policy.PolicySummary.Id' --output text \
  --profile brewbase-lab)
echo "Region SCP: $REGION_POLICY_ID"
```

---

## Task 4: Attach SCP to Workloads OU and verify

```bash
aws organizations attach-policy \
  --policy-id $REGION_POLICY_ID \
  --target-id $WORKLOADS_OU \
  --profile brewbase-lab

# Verify SCPs on Workloads OU
aws organizations list-policies-for-target \
  --target-id $WORKLOADS_OU \
  --filter SERVICE_CONTROL_POLICY \
  --query 'Policies[*].{Name:Name,Id:Id}' \
  --output table \
  --profile brewbase-lab
```

---

## Task 5: S3 public access block enforcement SCP

```json
// scp-deny-s3-public.json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "RequireS3PublicAccessBlock",
    "Effect": "Deny",
    "Action": "s3:PutBucketPublicAccessBlock",
    "Resource": "*",
    "Condition": {
      "StringEquals": {
        "s3:BlockPublicAcls": "false"
      }
    }
  }, {
    "Sid": "DenyDisablePublicAccessBlock",
    "Effect": "Deny",
    "Action": [
      "s3:DeletePublicAccessBlock",
      "s3:PutBucketAcl",
      "s3:PutBucketPolicy"
    ],
    "Resource": "*",
    "Condition": {
      "StringLike": {
        "s3:prefix": "public*"
      }
    }
  }]
}
```

```bash
S3_POLICY_ID=$(aws organizations create-policy \
  --name EnforceS3PublicAccessBlock \
  --description "Deny disabling S3 public access block settings" \
  --type SERVICE_CONTROL_POLICY \
  --content file://scp-deny-s3-public.json \
  --query 'Policy.PolicySummary.Id' --output text \
  --profile brewbase-lab)

aws organizations attach-policy \
  --policy-id $S3_POLICY_ID \
  --target-id $WORKLOADS_OU \
  --profile brewbase-lab

echo "S3 public access block SCP attached"
```
