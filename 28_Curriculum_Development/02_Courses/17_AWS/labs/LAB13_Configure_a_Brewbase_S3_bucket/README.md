# LAB13 — Configure a Brewbase S3 bucket with policies, versioning and lifecycle

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-free  
**Estimated cost:** S3 Standard storage is free under Free Tier (5 GB). Lifecycle transitions and presigned URL tests cost < $0.01 at lab scale.  
**Estimated time:** ~70 minutes  

## Objective

Create a private S3 bucket for Brewbase static assets, enforce HTTPS-only access with a bucket policy, enable versioning, demonstrate version recovery from accidental delete, configure a lifecycle rule for Glacier transition, and generate a presigned URL.

## Prerequisites

- `brewbase-lab` CLI profile
- Account ID available via `aws sts get-caller-identity`

## Steps

### Part A: Create the bucket

1. Set the bucket name and create the bucket:
```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)
BUCKET="brewbase-assets-${ACCOUNT_ID}"

aws s3api create-bucket \
  --bucket $BUCKET \
  --region ap-south-1 \
  --create-bucket-configuration LocationConstraint=ap-south-1 \
  --profile brewbase-lab
echo "Bucket: $BUCKET"
```

2. Enable Block Public Access (all four settings):
```bash
aws s3api put-public-access-block \
  --bucket $BUCKET \
  --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true \
  --profile brewbase-lab
```

3. Set SSE-S3 as the default encryption:
```bash
aws s3api put-bucket-encryption \
  --bucket $BUCKET \
  --server-side-encryption-configuration \
    '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}' \
  --profile brewbase-lab
```

### Part B: Apply bucket policy (HTTPS only)

4. Apply the HTTPS-only deny policy:
```bash
aws s3api put-bucket-policy \
  --bucket $BUCKET \
  --policy "{
    \"Version\": \"2012-10-17\",
    \"Statement\": [{
      \"Sid\": \"DenyNonHTTPS\",
      \"Effect\": \"Deny\",
      \"Principal\": \"*\",
      \"Action\": \"s3:*\",
      \"Resource\": [
        \"arn:aws:s3:::$BUCKET\",
        \"arn:aws:s3:::$BUCKET/*\"
      ],
      \"Condition\": {\"Bool\": {\"aws:SecureTransport\": false}}
    }]
  }" \
  --profile brewbase-lab
echo "Bucket policy applied"
```

### Part C: Versioning and recovery

5. Enable versioning:
```bash
aws s3api put-bucket-versioning \
  --bucket $BUCKET \
  --versioning-configuration Status=Enabled \
  --profile brewbase-lab
```

6. Upload the same key twice (creates two versions):
```bash
echo "Frontend asset version 1" | aws s3 cp - s3://$BUCKET/logo.png --profile brewbase-lab
echo "Frontend asset version 2" | aws s3 cp - s3://$BUCKET/logo.png --profile brewbase-lab
```

7. List versions and note both version IDs:
```bash
aws s3api list-object-versions --bucket $BUCKET --prefix logo.png \
  --query 'Versions[*].{VersionId:VersionId,IsLatest:IsLatest,LastModified:LastModified}' \
  --output table --profile brewbase-lab
```

8. Simulate an accidental delete and recover:
```bash
# Accidental delete (creates a delete marker)
aws s3 rm s3://$BUCKET/logo.png --profile brewbase-lab

# Confirm the object appears deleted
aws s3 ls s3://$BUCKET/ --profile brewbase-lab  # logo.png should not appear

# List delete markers
DM_VERSION=$(aws s3api list-object-versions --bucket $BUCKET --prefix logo.png \
  --query 'DeleteMarkers[0].VersionId' --output text --profile brewbase-lab)
echo "Delete marker: $DM_VERSION"

# Recover by removing the delete marker
aws s3api delete-object \
  --bucket $BUCKET \
  --key logo.png \
  --version-id $DM_VERSION \
  --profile brewbase-lab

# Confirm the object is back
aws s3 ls s3://$BUCKET/ --profile brewbase-lab  # logo.png should appear again
```

### Part D: Lifecycle rule

9. Configure the lifecycle rule:
```bash
aws s3api put-bucket-lifecycle-configuration \
  --bucket $BUCKET \
  --lifecycle-configuration '{
    "Rules": [{
      "ID": "glacier-after-30d",
      "Status": "Enabled",
      "Filter": {"Prefix": ""},
      "Transitions": [{"Days": 30, "StorageClass": "GLACIER_IR"}],
      "NoncurrentVersionExpiration": {"NoncurrentDays": 30}
    }]
  }' \
  --profile brewbase-lab
echo "Lifecycle rule applied"
```

### Part E: Presigned URL

10. Generate a presigned URL and test it:
```bash
PRESIGNED=$(aws s3 presign s3://$BUCKET/logo.png --expires-in 300 --profile brewbase-lab)
echo "URL: $PRESIGNED"

# Test with curl (no AWS credentials needed)
curl -s "$PRESIGNED"
# Expected: "Frontend asset version 2"
```

## Validation

Success criteria:
- Bucket shows `BlockPublicPolicy: true` in `get-public-access-block`
- Bucket policy denies non-HTTPS requests (verify with `get-bucket-policy`)
- Two versions of `logo.png` exist; delete marker recovery restores the object
- Lifecycle rule shows transition to GLACIER_IR at Day 30
- Presigned URL returns the object contents via curl without AWS credentials

## Cleanup

```bash
# Remove all versions and delete markers, then delete the bucket
for KEY_VERSION in $(aws s3api list-object-versions --bucket $BUCKET \
  --query 'Versions[*].[Key,VersionId]' --output text --profile brewbase-lab); do
  echo "Deleting: $KEY_VERSION"
done
# (Use the solution's cleanup script for a complete version-aware delete)

aws s3 rb s3://$BUCKET --force --profile brewbase-lab
echo "Bucket deleted"
```

## Stretch goals (optional)

1. Enable server access logging: configure the bucket to log all access requests to a separate `brewbase-logs-<account-id>` bucket. Examine the log entries after a few minutes.
2. Configure cross-region replication to ap-southeast-1. Create the destination bucket, enable versioning on both, and create the IAM replication role. Upload a new object and confirm it appears in the destination bucket within a minute.
3. Use S3 Object Lock in COMPLIANCE mode with a 1-year retention period on a test bucket. Try to delete an object and observe the WORM protection.
