# LAB17 — Deploy CloudFront in front of the Brewbase S3 origin with WAF

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** CloudFront data transfer: first 1 TB free, lab volume < 1 MB. WAF web ACL: $5/month ($0.007 for 2 hours). WAF rule groups: $1/month each × 1 rule group ($0.0014). Rate-based rule: $1/month. Total ≈ $0.01 for 2 hours.  
**Estimated time:** ~90 minutes (includes ~10 minutes waiting for CloudFront deployment)  

## Objective

Restrict S3 bucket access via Origin Access Control, deploy a WAF web ACL with OWASP protection and rate limiting, create a CloudFront distribution serving the Brewbase frontend, and verify that the S3 bucket is inaccessible directly.

## Prerequisites

- S3 bucket `brewbase-assets-<account-id>` from LAB13 (with Block Public Access enabled)
- `brewbase-lab` CLI profile

## Steps

### Part A: Create the OAC

1. Create an Origin Access Control:
```bash
OAC_ID=$(aws cloudfront create-origin-access-control \
  --origin-access-control-config '{
    "Name": "brewbase-s3-oac",
    "Description": "Secure access from CloudFront to S3",
    "SigningProtocol": "sigv4",
    "SigningBehavior": "always",
    "OriginAccessControlOriginType": "s3"
  }' \
  --query 'OriginAccessControl.Id' --output text \
  --profile brewbase-lab)
echo "OAC: $OAC_ID"
```

### Part B: Create the WAF web ACL (must be in us-east-1)

2. Create the WAF ACL:
```bash
WAF_ACL=$(aws wafv2 create-web-acl \
  --name brewbase-waf \
  --scope CLOUDFRONT \
  --region us-east-1 \
  --default-action Allow={} \
  --rules '[
    {
      "Name": "AWSManagedCommon",
      "Priority": 1,
      "OverrideAction": {"None": {}},
      "Statement": {
        "ManagedRuleGroupStatement": {"VendorName": "AWS", "Name": "AWSManagedRulesCommonRuleSet"}
      },
      "VisibilityConfig": {"SampledRequestsEnabled": true, "CloudWatchMetricsEnabled": true, "MetricName": "AWSManagedCommon"}
    },
    {
      "Name": "RateLimit100",
      "Priority": 2,
      "Action": {"Block": {}},
      "Statement": {"RateBasedStatement": {"Limit": 100, "AggregateKeyType": "IP"}},
      "VisibilityConfig": {"SampledRequestsEnabled": true, "CloudWatchMetricsEnabled": true, "MetricName": "RateLimit100"}
    }
  ]' \
  --visibility-config SampledRequestsEnabled=true,CloudWatchMetricsEnabled=true,MetricName=brewbase-waf \
  --query 'Summary.ARN' --output text \
  --profile brewbase-lab)
echo "WAF ARN: $WAF_ACL"
```

### Part C: Create the CloudFront distribution

3. Set variables and create the distribution:
```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)
BUCKET="brewbase-assets-${ACCOUNT_ID}"

DIST_ID=$(aws cloudfront create-distribution \
  --distribution-config "{
    \"CallerReference\": \"brewbase-$(date +%s)\",
    \"Comment\": \"Brewbase frontend CDN\",
    \"DefaultRootObject\": \"index.html\",
    \"Origins\": {
      \"Quantity\": 1,
      \"Items\": [{
        \"Id\": \"s3-origin\",
        \"DomainName\": \"${BUCKET}.s3.ap-south-1.amazonaws.com\",
        \"S3OriginConfig\": {\"OriginAccessIdentity\": \"\"},
        \"OriginAccessControlId\": \"$OAC_ID\"
      }]
    },
    \"DefaultCacheBehavior\": {
      \"TargetOriginId\": \"s3-origin\",
      \"ViewerProtocolPolicy\": \"redirect-to-https\",
      \"CachePolicyId\": \"658327ea-f89d-4fab-a63d-7e88639e58f6\",
      \"Compress\": true
    },
    \"WebACLId\": \"$WAF_ACL\",
    \"PriceClass\": \"PriceClass_100\",
    \"Enabled\": true
  }" \
  --query 'Distribution.Id' --output text \
  --profile brewbase-lab)

DIST_DOMAIN=$(aws cloudfront describe-distribution --id $DIST_ID \
  --query 'Distribution.DomainName' --output text --profile brewbase-lab)

echo "Distribution: $DIST_ID"
echo "URL: https://$DIST_DOMAIN"
```

4. Update the S3 bucket policy to allow only CloudFront OAC access:
```bash
DIST_ARN="arn:aws:cloudfront::${ACCOUNT_ID}:distribution/${DIST_ID}"

aws s3api put-bucket-policy --bucket $BUCKET --policy "{
  \"Version\": \"2012-10-17\",
  \"Statement\": [{
    \"Sid\": \"AllowCloudFrontOAC\",
    \"Effect\": \"Allow\",
    \"Principal\": {\"Service\": \"cloudfront.amazonaws.com\"},
    \"Action\": \"s3:GetObject\",
    \"Resource\": \"arn:aws:s3:::${BUCKET}/*\",
    \"Condition\": {\"StringEquals\": {\"AWS:SourceArn\": \"$DIST_ARN\"}}
  }]
}" --profile brewbase-lab
echo "Bucket policy updated"
```

### Part D: Test the distribution

5. Upload a test file to S3:
```bash
echo "<html><body><h1>Brewbase on CloudFront</h1></body></html>" > /tmp/index.html
aws s3 cp /tmp/index.html s3://$BUCKET/index.html \
  --content-type text/html --profile brewbase-lab
```

6. Wait for the distribution to deploy (~10 minutes):
```bash
echo "Waiting for CloudFront to deploy globally..."
aws cloudfront wait distribution-deployed --id $DIST_ID --profile brewbase-lab
echo "Deployed! Testing..."
```

7. Verify CloudFront serves the file and S3 direct URL is blocked:
```bash
# This should return the HTML
curl -s https://$DIST_DOMAIN/index.html

# This should return 403 AccessDenied (OAC bucket policy blocks direct access)
curl -s "https://${BUCKET}.s3.ap-south-1.amazonaws.com/index.html"
```

8. Perform a cache invalidation:
```bash
aws cloudfront create-invalidation \
  --distribution-id $DIST_ID \
  --paths /index.html \
  --profile brewbase-lab
echo "Cache invalidation submitted"
```

## Validation

Success criteria:
- `curl https://$DIST_DOMAIN/index.html` returns `<h1>Brewbase on CloudFront</h1>`
- `curl https://bucket.s3.amazonaws.com/index.html` returns `403 AccessDenied`
- WAF web ACL exists in us-east-1 with two rules
- Distribution shows `Status: Deployed` and `Enabled: true`

## Cleanup

```bash
# Disable distribution (required before deletion)
echo "Disable the distribution in the console: CloudFront → Distributions → $DIST_ID → Disable"
echo "After it reaches 'Disabled' status (~5 minutes), run:"
echo "aws cloudfront delete-distribution --id $DIST_ID --if-match \$(aws cloudfront get-distribution --id $DIST_ID --query ETag --output text --profile brewbase-lab) --profile brewbase-lab"

# Delete WAF ACL
WAF_ID_SHORT=$(aws wafv2 get-web-acl --name brewbase-waf --scope CLOUDFRONT \
  --region us-east-1 --query 'WebACL.Id' --output text --profile brewbase-lab)
WAF_LOCK=$(aws wafv2 get-web-acl --name brewbase-waf --scope CLOUDFRONT \
  --region us-east-1 --query 'LockToken' --output text --profile brewbase-lab)
aws wafv2 delete-web-acl --name brewbase-waf --scope CLOUDFRONT \
  --region us-east-1 --id $WAF_ID_SHORT --lock-token $WAF_LOCK \
  --profile brewbase-lab

# Delete OAC
OAC_ETAG=$(aws cloudfront get-origin-access-control --id $OAC_ID \
  --query ETag --output text --profile brewbase-lab)
aws cloudfront delete-origin-access-control --id $OAC_ID \
  --if-match $OAC_ETAG --profile brewbase-lab
```

## Stretch goals (optional)

1. Add a second origin (the ALB from LAB16) and a cache behavior for `/api/*` with the `CachingDisabled` managed policy (TTL=0). Verify that API requests pass through CloudFront to the ALB.
2. Enable CloudFront real-time logging: set up a Kinesis Data Stream and configure the distribution to send access logs there. Inspect the log records for WAF block decisions.
3. Create a WAF IP set containing your workstation's IP and add an allow rule with priority 0 that bypasses all other rules for that IP. Test that requests from your IP are always allowed even when the rate limit would trigger.
