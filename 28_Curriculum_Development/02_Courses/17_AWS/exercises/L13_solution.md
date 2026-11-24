# C17-L13 — S3: buckets, policies, versioning and lifecycle: Practical Assignment Solution

## Step 1: Create the private bucket

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)
BUCKET="brewbase-assets-${ACCOUNT_ID}"

aws s3api create-bucket \
  --bucket $BUCKET \
  --region ap-south-1 \
  --create-bucket-configuration LocationConstraint=ap-south-1 \
  --profile brewbase-lab

aws s3api put-public-access-block \
  --bucket $BUCKET \
  --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true \
  --profile brewbase-lab

aws s3api put-bucket-encryption \
  --bucket $BUCKET \
  --server-side-encryption-configuration \
    '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}' \
  --profile brewbase-lab

echo "Bucket $BUCKET created with Block Public Access and SSE-S3"
```

## Step 2: Apply the HTTPS-only bucket policy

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

echo "Bucket policy applied (HTTPS-only)"
```

## Step 3: Enable versioning; upload the same key twice; list versions

```bash
aws s3api put-bucket-versioning \
  --bucket $BUCKET \
  --versioning-configuration Status=Enabled \
  --profile brewbase-lab

echo "version 1 content" | aws s3 cp - s3://$BUCKET/test.txt --profile brewbase-lab
echo "version 2 content" | aws s3 cp - s3://$BUCKET/test.txt --profile brewbase-lab

echo "Versions of test.txt:"
aws s3api list-object-versions --bucket $BUCKET --prefix test.txt \
  --query 'Versions[*].{VersionId:VersionId,LastModified:LastModified,Size:Size}' \
  --output table --profile brewbase-lab
# Expected: two versions with different VersionIds
```

## Step 4: Configure lifecycle rule

```bash
aws s3api put-bucket-lifecycle-configuration \
  --bucket $BUCKET \
  --lifecycle-configuration '{
    "Rules": [{
      "ID": "glacier-and-cleanup",
      "Status": "Enabled",
      "Filter": {"Prefix": ""},
      "Transitions": [{
        "Days": 30,
        "StorageClass": "GLACIER_IR"
      }],
      "NoncurrentVersionExpiration": {"NoncurrentDays": 30}
    }]
  }' \
  --profile brewbase-lab

echo "Lifecycle rule configured: Glacier IR after 30 days, noncurrent versions expire after 30 days"

# Verify
aws s3api get-bucket-lifecycle-configuration --bucket $BUCKET --profile brewbase-lab
```

## Step 5: Generate presigned URL and test with curl

```bash
# Generate a presigned GET URL valid for 300 seconds
PRESIGNED_URL=$(aws s3 presign s3://$BUCKET/test.txt \
  --expires-in 300 \
  --profile brewbase-lab)
echo "Presigned URL: $PRESIGNED_URL"

# Test with curl (the HTTPS connection requires no AWS credentials)
curl -s "$PRESIGNED_URL"
# Expected: "version 2 content" (the latest version)
```

## Cleanup

```bash
# Delete all versions before deleting the bucket
aws s3api list-object-versions --bucket $BUCKET \
  --query '{Objects: Versions[].{Key:Key,VersionId:VersionId}}' \
  --output json | \
  aws s3api delete-objects --bucket $BUCKET --delete - --profile brewbase-lab 2>/dev/null || true

aws s3api list-object-versions --bucket $BUCKET \
  --query '{Objects: DeleteMarkers[].{Key:Key,VersionId:VersionId}}' \
  --output json | \
  aws s3api delete-objects --bucket $BUCKET --delete - --profile brewbase-lab 2>/dev/null || true

aws s3api delete-bucket --bucket $BUCKET --profile brewbase-lab
echo "Bucket $BUCKET deleted"
```
