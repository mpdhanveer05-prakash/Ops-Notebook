# C17-L15 — CloudTrail, Config and AWS Security Hub: Practical Assignment Solution

## Step 1: Verify the CloudTrail trail from LAB04

```bash
aws cloudtrail describe-trails --profile brewbase-lab \
  --query 'trailList[*].{Name:Name,MultiRegion:IsMultiRegionTrail,LogValidation:LogFileValidationEnabled,Bucket:S3BucketName}'
# Expected: brewbase-trail, IsMultiRegionTrail: true, LogFileValidationEnabled: true

# Verify logging is active
aws cloudtrail get-trail-status --name brewbase-trail --profile brewbase-lab \
  --query '{IsLogging:IsLogging,LatestDelivery:LatestDeliveryTime}'
# Expected: IsLogging: true
```

## Step 2: Create Config rules

```bash
# s3-bucket-public-access-prohibited
aws configservice put-config-rule \
  --config-rule '{
    "ConfigRuleName": "s3-bucket-public-access-prohibited",
    "Description": "S3 buckets must block public access",
    "Source": {
      "Owner": "AWS",
      "SourceIdentifier": "S3_BUCKET_PUBLIC_ACCESS_PROHIBITED"
    }
  }' \
  --profile brewbase-lab

# ec2-imdsv2-check
aws configservice put-config-rule \
  --config-rule '{
    "ConfigRuleName": "ec2-imdsv2-check",
    "Description": "EC2 instances must use IMDSv2",
    "Source": {
      "Owner": "AWS",
      "SourceIdentifier": "EC2_IMDSV2_CHECK"
    }
  }' \
  --profile brewbase-lab

echo "Config rules created. Wait 10-15 minutes for initial evaluation."
```

## Step 3: Wait and check compliance

```bash
# After ~10-15 minutes:
aws configservice describe-compliance-by-config-rule \
  --config-rule-names s3-bucket-public-access-prohibited ec2-imdsv2-check \
  --profile brewbase-lab \
  --query 'ComplianceByConfigRules[*].{Rule:ConfigRuleName,Compliance:Compliance.ComplianceType}'

# To see which specific resources are NON_COMPLIANT:
aws configservice get-compliance-details-by-config-rule \
  --config-rule-name ec2-imdsv2-check \
  --compliance-types NON_COMPLIANT \
  --profile brewbase-lab \
  --query 'EvaluationResults[*].EvaluationResultIdentifier.EvaluationResultQualifier.{ResourceType:ResourceType,ResourceId:ResourceId}'
```

## Step 4: Remediate NON_COMPLIANT EC2 instance (IMDSv2)

```bash
# If a specific instance is non-compliant (replace INSTANCE_ID):
NON_COMPLIANT_INSTANCE="i-xxxxxxxxxxxxxxxxx"

aws ec2 modify-instance-metadata-options \
  --instance-id $NON_COMPLIANT_INSTANCE \
  --http-tokens required \
  --http-endpoint enabled \
  --profile brewbase-lab

echo "IMDSv2 enforced on $NON_COMPLIANT_INSTANCE"

# Trigger re-evaluation to confirm compliance
aws configservice start-config-rules-evaluation \
  --config-rule-names ec2-imdsv2-check \
  --profile brewbase-lab

# Wait 2 minutes then re-check
sleep 120
aws configservice get-compliance-details-by-config-rule \
  --config-rule-name ec2-imdsv2-check \
  --compliance-types NON_COMPLIANT \
  --profile brewbase-lab
# Expected: empty list (all instances now compliant)
```

## Step 5: Find recent StopInstances events in CloudTrail

```bash
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=StopInstances \
  --max-results 5 \
  --query 'Events[*].{
    Time:EventTime,
    Principal:Username,
    EventId:EventId
  }' \
  --profile brewbase-lab
# If Username is null, the call came from an IAM role session; inspect CloudTrailEvent for userIdentity details

# To see the full event JSON for the most recent StopInstances:
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=StopInstances \
  --max-results 1 \
  --query 'Events[0].CloudTrailEvent' \
  --output text \
  --profile brewbase-lab | python -m json.tool
# Look for: userIdentity.arn, sourceIPAddress, requestParameters.instancesSet
```
