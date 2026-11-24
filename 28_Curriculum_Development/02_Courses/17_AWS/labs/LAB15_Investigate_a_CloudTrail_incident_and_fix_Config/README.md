# LAB15 — Investigate a CloudTrail incident and fix a Config violation

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-free  
**Estimated cost:** AWS Config recorder: $0.003/resource/month × ~30 resources = $0.09 for 2 hours. Config rules: $0.001/evaluation. Total < $0.15.  
**Estimated time:** ~70 minutes  

## Broken start

This lab begins with a misconfigured environment:
- An EC2 instance was launched with `HttpTokens: optional` (IMDSv1 allowed)
- An S3 bucket was created without Block Public Access enabled

Your task is to find the CloudTrail events that show who created these misconfigured resources, identify the Config NON_COMPLIANT findings, and remediate both resources.

## Setup (broken state)

The lab environment (created by an administrator) has these pre-existing violations:

```bash
# Instance with IMDSv1 allowed (replace with the actual instance ID from your environment)
export BAD_INSTANCE="<instance-id-from-instructor>"

# Bucket without block public access
export BAD_BUCKET="brewbase-misconfigured-<account-id>"
```

If running this lab self-directed, create the violations yourself:
```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)
BAD_BUCKET="brewbase-misconfigured-${ACCOUNT_ID}"

# Create a bucket without Block Public Access (intentionally misconfigured for lab)
aws s3api create-bucket \
  --bucket $BAD_BUCKET \
  --region ap-south-1 \
  --create-bucket-configuration LocationConstraint=ap-south-1 \
  --profile brewbase-lab

# Note: Block Public Access is NOT enabled above — intentional for lab demonstration
```

## Steps

### Part A: Enable Config and deploy rules

1. Enable the Config recorder if not already running:
```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)

aws configservice put-configuration-recorder \
  --configuration-recorder '{
    "name": "default",
    "roleARN": "arn:aws:iam::'"$ACCOUNT_ID"':role/aws-service-role/config.amazonaws.com/AWSServiceRoleForConfig",
    "recordingGroup": {"allSupported": true, "includeGlobalResourceTypes": true}
  }' \
  --profile brewbase-lab

aws configservice start-configuration-recorder --configuration-recorder-name default \
  --profile brewbase-lab
```

2. Deploy the two Config rules:
```bash
aws configservice put-config-rule \
  --config-rule '{"ConfigRuleName":"s3-bucket-public-access-prohibited","Source":{"Owner":"AWS","SourceIdentifier":"S3_BUCKET_PUBLIC_ACCESS_PROHIBITED"}}' \
  --profile brewbase-lab

aws configservice put-config-rule \
  --config-rule '{"ConfigRuleName":"ec2-imdsv2-check","Source":{"Owner":"AWS","SourceIdentifier":"EC2_IMDSV2_CHECK"}}' \
  --profile brewbase-lab

echo "Config rules deployed. Wait 10-15 minutes for initial evaluation."
```

### Part B: Investigate with CloudTrail

3. Find who created the misconfigured S3 bucket:
```bash
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=ResourceName,AttributeValue=$BAD_BUCKET \
  --query 'Events[?EventName==`CreateBucket`].{Time:EventTime,Principal:Username,EventId:EventId}' \
  --profile brewbase-lab
```

4. Find who launched the EC2 instance with IMDSv1:
```bash
# Look for recent RunInstances events
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=RunInstances \
  --max-results 10 \
  --query 'Events[*].{Time:EventTime,Principal:Username}' \
  --profile brewbase-lab

# Get the full event to check MetadataOptions in requestParameters
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=RunInstances \
  --max-results 1 \
  --query 'Events[0].CloudTrailEvent' \
  --output text \
  --profile brewbase-lab | python -m json.tool | grep -A 5 "metadataOptions"
# Look for: "httpTokens": "optional"
```

### Part C: Review Config findings

5. After ~15 minutes, check for NON_COMPLIANT resources:
```bash
aws configservice get-compliance-details-by-config-rule \
  --config-rule-name s3-bucket-public-access-prohibited \
  --compliance-types NON_COMPLIANT \
  --profile brewbase-lab

aws configservice get-compliance-details-by-config-rule \
  --config-rule-name ec2-imdsv2-check \
  --compliance-types NON_COMPLIANT \
  --profile brewbase-lab
```

### Part D: Remediate both violations

6. Fix the S3 bucket:
```bash
aws s3api put-public-access-block \
  --bucket $BAD_BUCKET \
  --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true \
  --profile brewbase-lab
echo "S3 Block Public Access enabled on $BAD_BUCKET"
```

7. Fix the EC2 instance:
```bash
aws ec2 modify-instance-metadata-options \
  --instance-id $BAD_INSTANCE \
  --http-tokens required \
  --http-endpoint enabled \
  --profile brewbase-lab
echo "IMDSv2 enforced on $BAD_INSTANCE"
```

8. Trigger re-evaluation and verify compliance:
```bash
aws configservice start-config-rules-evaluation \
  --config-rule-names s3-bucket-public-access-prohibited ec2-imdsv2-check \
  --profile brewbase-lab

echo "Waiting 3 minutes for re-evaluation..."
sleep 180

aws configservice describe-compliance-by-config-rule \
  --config-rule-names s3-bucket-public-access-prohibited ec2-imdsv2-check \
  --profile brewbase-lab \
  --query 'ComplianceByConfigRules[*].{Rule:ConfigRuleName,Status:Compliance.ComplianceType}'
# Expected: both rules COMPLIANT
```

## Validation

Success criteria:
- CloudTrail lookup identifies the principal who created the misconfigured resources
- Config shows NON_COMPLIANT for both resources before remediation
- After remediation, both rules show COMPLIANT
- `describe-instances` shows `HttpTokens: required` for the fixed instance
- `get-public-access-block` shows all four settings as `true` for the fixed bucket

## Cleanup

```bash
# Delete the lab bucket
aws s3 rb s3://$BAD_BUCKET --force --profile brewbase-lab

# Delete Config rules (keep the recorder running if other lessons need it)
aws configservice delete-config-rule --config-rule-name s3-bucket-public-access-prohibited --profile brewbase-lab
aws configservice delete-config-rule --config-rule-name ec2-imdsv2-check --profile brewbase-lab

echo "Cleanup complete"
```

## Stretch goals (optional)

1. Create an EventBridge rule that sends a notification to your SNS topic whenever a Config rule records a NON_COMPLIANT result. This provides near-real-time alerting instead of polling the Config API.
2. Enable Security Hub (`aws securityhub enable-security-hub`) and explore the FSBP findings. Find the finding that corresponds to the S3 and EC2 violations you fixed.
3. Use `aws cloudtrail validate-logs` on your CloudTrail S3 bucket to verify log file integrity. This requires the trail to have been active for at least 1 hour with log file validation enabled.
