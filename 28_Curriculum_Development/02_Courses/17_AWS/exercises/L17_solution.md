# C17-L17 — CloudFront and WAF: Practical Assignment Solution

## Step 1: Create OAC

```bash
OAC_ID=$(aws cloudfront create-origin-access-control \
  --origin-access-control-config '{
    "Name": "brewbase-s3-oac",
    "Description": "OAC for brewbase-assets S3 bucket",
    "SigningProtocol": "sigv4",
    "SigningBehavior": "always",
    "OriginAccessControlOriginType": "s3"
  }' \
  --query 'OriginAccessControl.Id' --output text \
  --profile brewbase-lab)
echo "OAC: $OAC_ID"
```

## Step 2: Update the S3 bucket policy

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)
BUCKET="brewbase-assets-${ACCOUNT_ID}"

# Get the distribution ARN (after creating the distribution, see Step 4)
# For now, note the placeholder — fill in $DIST_ARN after Step 4

# Example bucket policy (run after getting DIST_ARN):
# DIST_ARN="arn:aws:cloudfront::${ACCOUNT_ID}:distribution/${DIST_ID}"
# aws s3api put-bucket-policy --bucket $BUCKET --policy "{
#   \"Version\": \"2012-10-17\",
#   \"Statement\": [{
#     \"Sid\": \"AllowCloudFrontOAC\",
#     \"Effect\": \"Allow\",
#     \"Principal\": {\"Service\": \"cloudfront.amazonaws.com\"},
#     \"Action\": \"s3:GetObject\",
#     \"Resource\": \"arn:aws:s3:::${BUCKET}/*\",
#     \"Condition\": {\"StringEquals\": {\"AWS:SourceArn\": \"$DIST_ARN\"}}
#   }]
# }" --profile brewbase-lab
```

## Step 3: Create the WAF web ACL (us-east-1)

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
        "ManagedRuleGroupStatement": {
          "VendorName": "AWS",
          "Name": "AWSManagedRulesCommonRuleSet"
        }
      },
      "VisibilityConfig": {
        "SampledRequestsEnabled": true,
        "CloudWatchMetricsEnabled": true,
        "MetricName": "AWSManagedCommon"
      }
    },
    {
      "Name": "RateLimit100",
      "Priority": 2,
      "Action": {"Block": {}},
      "Statement": {
        "RateBasedStatement": {
          "Limit": 100,
          "AggregateKeyType": "IP"
        }
      },
      "VisibilityConfig": {
        "SampledRequestsEnabled": true,
        "CloudWatchMetricsEnabled": true,
        "MetricName": "RateLimit100"
      }
    }
  ]' \
  --visibility-config \
    SampledRequestsEnabled=true,CloudWatchMetricsEnabled=true,MetricName=brewbase-waf \
  --query 'Summary.ARN' --output text \
  --profile brewbase-lab)
echo "WAF ACL ARN: $WAF_ACL"
```

## Step 4: Create the CloudFront distribution

```bash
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
echo "Distribution ID: $DIST_ID"

DIST_DOMAIN=$(aws cloudfront describe-distribution --id $DIST_ID \
  --query 'Distribution.DomainName' --output text --profile brewbase-lab)
echo "CloudFront URL: https://$DIST_DOMAIN"
```

## Step 5: Upload index.html and verify via CloudFront URL

```bash
# Upload a simple HTML file to the S3 bucket
echo "<html><body><h1>Brewbase</h1></body></html>" > /tmp/index.html
aws s3 cp /tmp/index.html s3://$BUCKET/index.html --profile brewbase-lab

# Wait for distribution to deploy (5-10 minutes)
echo "Waiting for CloudFront deployment (10 min)..."
sleep 600

# Verify via CloudFront (should return the HTML)
curl -s https://$DIST_DOMAIN/index.html

# Verify that direct S3 URL is blocked (OAC)
curl -s "https://${BUCKET}.s3.ap-south-1.amazonaws.com/index.html"
# Expected: 403 AccessDenied (blocked by OAC bucket policy)

# Perform a cache invalidation
aws cloudfront create-invalidation \
  --distribution-id $DIST_ID \
  --paths /index.html \
  --profile brewbase-lab
echo "Invalidation submitted"
```

## Cleanup

```bash
# Disable and delete the distribution (must disable first)
ETAG=$(aws cloudfront get-distribution-config --id $DIST_ID \
  --query 'ETag' --output text --profile brewbase-lab)

CONFIG=$(aws cloudfront get-distribution-config --id $DIST_ID \
  --query 'DistributionConfig' --profile brewbase-lab)

# Set Enabled: false and update
# (In practice, use the console or modify the JSON config to set Enabled: false)
echo "Disable the distribution in the AWS console, then wait ~10 min before deletion."

# Delete WAF ACL (us-east-1)
WAF_ID=$(aws wafv2 get-web-acl --name brewbase-waf --scope CLOUDFRONT \
  --region us-east-1 --query 'WebACL.Id' --output text --profile brewbase-lab)
WAF_ETAG=$(aws wafv2 get-web-acl --name brewbase-waf --scope CLOUDFRONT \
  --region us-east-1 --query 'LockToken' --output text --profile brewbase-lab)
aws wafv2 delete-web-acl --name brewbase-waf --scope CLOUDFRONT \
  --region us-east-1 --id $WAF_ID --lock-token $WAF_ETAG \
  --profile brewbase-lab

# Delete OAC
aws cloudfront delete-origin-access-control --id $OAC_ID \
  --if-match $(aws cloudfront get-origin-access-control --id $OAC_ID \
    --query 'ETag' --output text --profile brewbase-lab) \
  --profile brewbase-lab
echo "Cleanup complete"
```
