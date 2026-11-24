# LAB32 — Enable GuardDuty, Config, and Security Hub

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** GuardDuty: first 30 days free, then ~$1–2/month. Config: $0.003/configuration item. Security Hub: first 30 days free. Total for 1hr: ~$0.00–0.01.  
**Estimated time:** ~90 minutes  
**broken_start:** true — the lab IAM role for AWS Config is missing the `config:PutConfigurationRecorder` permission, causing the Config setup to fail. Students must diagnose the AccessDenied error and add the missing policy.

## Objective

Diagnose a misconfigured Config IAM role, fix it, then enable GuardDuty, Config (with compliance rules), Security Hub, and account-level S3 Block Public Access for the Brewbase account.

## Prerequisites

- `brewbase-lab` CLI profile
- The Brewbase production account with the full stack from LAB31

## Broken start — diagnose the issue

The lab starts with an IAM role `AWSConfigRole` that is missing the `config:PutConfigurationRecorder` and `config:StartConfigurationRecorder` permissions. The symptom: running `aws configservice put-configuration-recorder ...` returns `AccessDenied`.

**Clue**: check the role's policies:
```bash
aws iam list-role-policies --role-name AWSConfigRole --profile brewbase-lab
aws iam list-attached-role-policies --role-name AWSConfigRole --profile brewbase-lab
```

**Expected diagnosis**: the role only has `AWSConfigRole` (the managed policy for the Config delivery role), but not the permissions to call Config APIs. Fix: attach `AWS_ConfigRole` managed policy (which includes `config:*` permissions) or attach the AWS managed policy `AWS_ConfigRole`.

**Fix**:
```bash
aws iam attach-role-policy \
  --role-name AWSConfigRole \
  --policy-arn arn:aws:iam::aws:policy/service-role/AWS_ConfigRole \
  --profile brewbase-lab
```

## Steps

### Part A: Enable GuardDuty

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)

DETECTOR_ID=$(aws guardduty create-detector \
  --enable \
  --finding-publishing-frequency FIFTEEN_MINUTES \
  --query 'DetectorId' --output text \
  --profile brewbase-lab)
echo "GuardDuty Detector: $DETECTOR_ID"

# Generate sample findings for testing
aws guardduty create-sample-findings \
  --detector-id $DETECTOR_ID \
  --finding-types "UnauthorizedAccess:IAMUser/MaliciousIPCaller" "CryptoCurrency:EC2/BitcoinTool.B" \
  --profile brewbase-lab

echo "Sample findings generated — check GuardDuty console"
```

### Part B: Enable AWS Config

```bash
# Create S3 bucket for Config logs
aws s3 mb s3://brewbase-config-$ACCOUNT_ID --region ap-south-1 --profile brewbase-lab

aws s3api put-bucket-policy \
  --bucket brewbase-config-$ACCOUNT_ID \
  --policy "{
    \"Version\":\"2012-10-17\",
    \"Statement\":[{
      \"Sid\":\"AWSConfigBucketPermissionsCheck\",
      \"Effect\":\"Allow\",
      \"Principal\":{\"Service\":\"config.amazonaws.com\"},
      \"Action\":\"s3:GetBucketAcl\",
      \"Resource\":\"arn:aws:s3:::brewbase-config-$ACCOUNT_ID\"
    },{
      \"Sid\":\"AWSConfigBucketDelivery\",
      \"Effect\":\"Allow\",
      \"Principal\":{\"Service\":\"config.amazonaws.com\"},
      \"Action\":\"s3:PutObject\",
      \"Resource\":\"arn:aws:s3:::brewbase-config-$ACCOUNT_ID/AWSLogs/$ACCOUNT_ID/Config/*\"
    }]
  }" \
  --profile brewbase-lab

# Create Config role
aws iam create-role --role-name AWSConfigRole \
  --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"config.amazonaws.com"},"Action":"sts:AssumeRole"}]}' \
  --profile brewbase-lab 2>/dev/null || echo "Role exists"

aws iam attach-role-policy --role-name AWSConfigRole \
  --policy-arn arn:aws:iam::aws:policy/service-role/AWS_ConfigRole \
  --profile brewbase-lab

# Enable Config (this will fail if the role is broken — see broken_start)
aws configservice put-configuration-recorder \
  --configuration-recorder "name=default,roleARN=arn:aws:iam::$ACCOUNT_ID:role/AWSConfigRole" \
  --recording-group allSupported=true,includeGlobalResourceTypes=true \
  --profile brewbase-lab

aws configservice put-delivery-channel \
  --delivery-channel "name=default,s3BucketName=brewbase-config-$ACCOUNT_ID" \
  --profile brewbase-lab

aws configservice start-configuration-recorder \
  --configuration-recorder-name default \
  --profile brewbase-lab

echo "AWS Config enabled"

# Add compliance rules
for RULE in rds-storage-encrypted s3-bucket-public-read-prohibited ec2-imdsv2-check; do
  aws configservice put-config-rule \
    --config-rule "{\"ConfigRuleName\":\"$RULE\",\"Source\":{\"Owner\":\"AWS\",\"SourceIdentifier\":\"$(echo $RULE | tr '[:lower:]-' '[:upper:]_')\"}}" \
    --profile brewbase-lab 2>/dev/null && echo "Rule created: $RULE"
done
```

### Part C: Enable Security Hub

```bash
aws securityhub enable-security-hub \
  --enable-default-standards \
  --profile brewbase-lab
echo "Security Hub enabled — check console for FSBP score after 15 minutes"
```

### Part D: Account-level S3 Block Public Access

```bash
aws s3control put-public-access-block \
  --account-id $ACCOUNT_ID \
  --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true \
  --profile brewbase-lab

aws s3control get-public-access-block \
  --account-id $ACCOUNT_ID \
  --profile brewbase-lab
```

### Part E: IAM Access Analyzer

```bash
aws accessanalyzer create-analyzer \
  --analyzer-name brewbase-account-analyzer \
  --type ACCOUNT \
  --profile brewbase-lab

sleep 30
aws accessanalyzer list-findings \
  --analyzer-arn "arn:aws:access-analyzer:ap-south-1:$ACCOUNT_ID:analyzer/brewbase-account-analyzer" \
  --query 'findings[*].{Resource:resource,ResourceType:resourceType,IsPublic:isPublic}' \
  --output table \
  --profile brewbase-lab
```

## Validation

Success criteria:
- GuardDuty detector exists with status `ENABLED`
- AWS Config recorder is `RECORDING` and rules show `COMPLIANT` for encrypted resources
- Security Hub is enabled (check console for FSBP score)
- `get-public-access-block` returns all four `true`
- Access Analyzer has no `ACTIVE` findings with `IsPublic: true`

## Cleanup

```bash
# GuardDuty
aws guardduty delete-detector --detector-id $DETECTOR_ID --profile brewbase-lab

# Config
aws configservice stop-configuration-recorder --configuration-recorder-name default --profile brewbase-lab
aws configservice delete-delivery-channel --delivery-channel-name default --profile brewbase-lab
aws configservice delete-configuration-recorder --configuration-recorder-name default --profile brewbase-lab
for RULE in rds-storage-encrypted s3-bucket-public-read-prohibited ec2-imdsv2-check; do
  aws configservice delete-config-rule --config-rule-name $RULE --profile brewbase-lab
done

# Security Hub
aws securityhub disable-security-hub --profile brewbase-lab

# Access Analyzer
aws accessanalyzer delete-analyzer --analyzer-name brewbase-account-analyzer --profile brewbase-lab

# S3 Config bucket
aws s3 rm s3://brewbase-config-$ACCOUNT_ID --recursive --profile brewbase-lab
aws s3 rb s3://brewbase-config-$ACCOUNT_ID --profile brewbase-lab

echo "Cleanup complete"
```
