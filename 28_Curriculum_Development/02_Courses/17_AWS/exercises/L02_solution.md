# C17-L02 — IAM: users, groups, roles and policies: Practical Assignment Solution

## Step 1: IAM role model for Brewbase

| Role | Purpose | Can do | Cannot do |
|---|---|---|---|
| `brewbase-developer` | Day-to-day development work | Describe EC2/RDS/ELB, read S3 menu bucket, read CloudWatch logs | Write to production, modify IAM, delete resources |
| `brewbase-readonly` | Auditors, on-call viewers | Describe all resources, read logs and metrics | Write anything, modify anything |
| `brewbase-admin` | Account administration (MFA required) | Full EC2/RDS/S3/IAM within the account | Cannot disable CloudTrail or leave the organization (SCP) |
| `brewbase-instance-role` | EC2 instances and ECS tasks | Read menu S3 bucket, write app logs, read SSM parameters, describe EC2 | Modify IAM, access other accounts, modify billing |

## Step 2: brewbase-readonly permissions policy JSON

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "EC2ReadOnly",
      "Effect": "Allow",
      "Action": [
        "ec2:Describe*",
        "ec2:Get*",
        "elasticloadbalancing:Describe*"
      ],
      "Resource": "*"
    },
    {
      "Sid": "S3MenuBucketRead",
      "Effect": "Allow",
      "Action": [
        "s3:GetObject",
        "s3:ListBucket"
      ],
      "Resource": [
        "arn:aws:s3:::brewbase-menu",
        "arn:aws:s3:::brewbase-menu/*"
      ]
    },
    {
      "Sid": "RDSReadOnly",
      "Effect": "Allow",
      "Action": [
        "rds:Describe*",
        "rds:List*"
      ],
      "Resource": "*"
    },
    {
      "Sid": "CloudWatchReadOnly",
      "Effect": "Allow",
      "Action": [
        "cloudwatch:GetMetricStatistics",
        "cloudwatch:GetMetricData",
        "cloudwatch:DescribeAlarms",
        "cloudwatch:ListMetrics",
        "logs:GetLogEvents",
        "logs:FilterLogEvents",
        "logs:DescribeLogGroups",
        "logs:DescribeLogStreams"
      ],
      "Resource": "*"
    }
  ]
}
```

## Step 3: brewbase-admin trust policy requiring MFA

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "AllowAssumeWithMFA",
      "Effect": "Allow",
      "Principal": {
        "AWS": "arn:aws:iam::123456789012:root"
      },
      "Action": "sts:AssumeRole",
      "Condition": {
        "Bool": {
          "aws:MultiFactorAuthPresent": "true"
        },
        "NumericLessThan": {
          "aws:MultiFactorAuthAge": "3600"
        }
      }
    }
  ]
}
```

The `aws:MultiFactorAuthAge` condition (maximum 3600 seconds = 1 hour) ensures the MFA was performed recently, not days ago in a persistent session.

## Step 4: Validate with Access Analyzer

```bash
# Save the readonly policy
cat > /tmp/brewbase-readonly-policy.json << 'ENDPOLICY'
{ ... paste the JSON above ... }
ENDPOLICY

# Validate
aws accessanalyzer validate-policy \
  --policy-document file:///tmp/brewbase-readonly-policy.json \
  --policy-type IDENTITY_POLICY

# Expected output (no findings):
# {
#   "findings": []
# }

# Validate the trust policy (use RESOURCE_POLICY for trust policies)
aws accessanalyzer validate-policy \
  --policy-document file:///tmp/brewbase-admin-trust.json \
  --policy-type RESOURCE_POLICY
```

If Access Analyzer returns findings, read the `issueCode` and `findingDetails` to understand what to fix. Common findings:
- `MISSING_VERSION`: add `"Version": "2012-10-17"` to the policy
- `PASS_ROLE_WITH_STAR_IN_RESOURCE`: scope `iam:PassRole` to specific role ARNs
