# L32 Practical Assignment — Solution

**C17-L32 — Security hardening and compliance**

---

## Task 1: Enable GuardDuty and generate a sample finding

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)

# Enable GuardDuty
DETECTOR_ID=$(aws guardduty create-detector \
  --enable \
  --finding-publishing-frequency FIFTEEN_MINUTES \
  --query 'DetectorId' --output text \
  --profile brewbase-lab)
echo "Detector ID: $DETECTOR_ID"

# Generate sample findings (all types — safe, no actual actions taken)
aws guardduty create-sample-findings \
  --detector-id $DETECTOR_ID \
  --finding-types \
    "UnauthorizedAccess:IAMUser/MaliciousIPCaller" \
    "CryptoCurrency:EC2/BitcoinTool.B" \
    "Recon:IAMUser/UserPermissions" \
  --profile brewbase-lab

# List generated findings
aws guardduty list-findings \
  --detector-id $DETECTOR_ID \
  --finding-criteria '{"Criterion":{"type":{"Eq":["SampleFinding:true"]}}}' \
  --query 'FindingIds[0:3]' \
  --profile brewbase-lab
```

---

## Task 2: Enable AWS Config with compliance rules

```bash
# Create Config S3 bucket
aws s3 mb s3://brewbase-config-$ACCOUNT_ID --region ap-south-1 --profile brewbase-lab
aws s3api put-bucket-versioning \
  --bucket brewbase-config-$ACCOUNT_ID \
  --versioning-configuration Status=Enabled \
  --profile brewbase-lab

# Enable Config recorder and delivery channel
aws configservice put-configuration-recorder \
  --configuration-recorder '{
    "name":"default",
    "roleARN":"arn:aws:iam::'"$ACCOUNT_ID"':role/AWSConfigRole",
    "recordingGroup":{"allSupported":true,"includeGlobalResourceTypes":true}
  }' \
  --profile brewbase-lab

aws configservice put-delivery-channel \
  --delivery-channel "name=default,s3BucketName=brewbase-config-$ACCOUNT_ID" \
  --profile brewbase-lab

aws configservice start-configuration-recorder \
  --configuration-recorder-name default \
  --profile brewbase-lab

# Add Config rules
aws configservice put-config-rule \
  --config-rule '{"ConfigRuleName":"rds-storage-encrypted","Source":{"Owner":"AWS","SourceIdentifier":"RDS_STORAGE_ENCRYPTED"}}' \
  --profile brewbase-lab

aws configservice put-config-rule \
  --config-rule '{"ConfigRuleName":"ec2-imdsv2-check","Source":{"Owner":"AWS","SourceIdentifier":"EC2_IMDSV2_CHECK"}}' \
  --profile brewbase-lab

aws configservice put-config-rule \
  --config-rule '{"ConfigRuleName":"s3-bucket-public-read-prohibited","Source":{"Owner":"AWS","SourceIdentifier":"S3_BUCKET_PUBLIC_READ_PROHIBITED"}}' \
  --profile brewbase-lab

echo "Config rules created — evaluation runs within 15 minutes"
```

---

## Task 3: Enable Security Hub and check score

```bash
aws securityhub enable-security-hub \
  --enable-default-standards \
  --profile brewbase-lab

# After ~15 minutes, check the score
aws securityhub describe-standards-controls \
  --standards-subscription-arn "arn:aws:securityhub:ap-south-1:$ACCOUNT_ID:subscription/aws-foundational-security-best-practices/v/1.0.0" \
  --query 'Controls[?ControlStatus==`FAILED`][0:5].{Id:ControlId,Title:Title,Status:ControlStatus}' \
  --profile brewbase-lab
```

---

## Task 4: IAM Access Analyzer

```bash
aws accessanalyzer create-analyzer \
  --analyzer-name brewbase-account-analyzer \
  --type ACCOUNT \
  --profile brewbase-lab

# List any findings (cross-account or public resource sharing)
sleep 30
aws accessanalyzer list-findings \
  --analyzer-arn "arn:aws:access-analyzer:ap-south-1:$ACCOUNT_ID:analyzer/brewbase-account-analyzer" \
  --query 'findings[*].{Resource:resource,ResourceType:resourceType,Status:status,IsPublic:isPublic}' \
  --output table \
  --profile brewbase-lab
```

---

## Task 5: Account-level S3 Block Public Access

```bash
aws s3control put-public-access-block \
  --account-id $ACCOUNT_ID \
  --public-access-block-configuration \
    BlockPublicAcls=true,\
    IgnorePublicAcls=true,\
    BlockPublicPolicy=true,\
    RestrictPublicBuckets=true \
  --profile brewbase-lab

# Verify
aws s3control get-public-access-block \
  --account-id $ACCOUNT_ID \
  --profile brewbase-lab
# Expected: all four values: true
```
