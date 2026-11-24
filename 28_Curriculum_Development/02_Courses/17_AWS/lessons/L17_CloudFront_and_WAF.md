---
id: C17-L17
title: "Auto Scaling groups and safe instance replacement"
course: C17
module: C17-M4
lesson_number: 17
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 135
---

## 1. Lesson introduction

Amazon CloudFront is a global Content Delivery Network (CDN) with 450+ edge locations. AWS WAF (Web Application Firewall) protects web applications from common exploits (SQL injection, XSS, rate limiting). For Brewbase, CloudFront sits in front of the ALB and S3 static assets, caching frontend content at the edge and protecting the origin from DDoS and application-layer attacks via WAF.

This lesson covers CloudFront distributions, origins and behaviors, cache policies, WAF web ACLs, and AWS Shield.

## 2. Prerequisites

- Completed C17-L13 (S3 for static asset origin)
- Completed C17-L16 (ALB as the API origin)

## 3. Learning objectives

- Create a CloudFront distribution with an S3 origin (OAC) and ALB origin
- Configure cache behaviors to route `/api/*` to the ALB origin uncached and `/*` to S3 cached
- Create a WAF web ACL with AWS managed rule groups and attach it to the distribution
- Understand Origin Access Control (OAC) for secure S3 origin access

## 4. Conceptual explanation

### CloudFront distribution components

A **distribution** is a CloudFront deployment with a DNS name (`xxxxxxxx.cloudfront.net`). It has:
- **Origins**: the backend servers/buckets CloudFront fetches content from (S3, ALB, EC2, custom HTTP)
- **Cache behaviors**: rules mapping URL path patterns to origins with cache policies
- **Viewer protocol policy**: HTTP only, HTTPS only, or redirect HTTP to HTTPS
- **Price class**: which edge locations to use (All, PriceClass_100 for North America/Europe only, PriceClass_200 for most regions)

### Origin Access Control (OAC)

For S3 origins, OAC replaces the legacy OAI (Origin Access Identity). OAC allows CloudFront to sign requests to S3 using SigV4, restricting bucket access so the bucket is only accessible via CloudFront, not directly via the S3 URL.

Bucket policy with OAC:
```json
{
  "Principal": {"Service": "cloudfront.amazonaws.com"},
  "Action": "s3:GetObject",
  "Resource": "arn:aws:s3:::bucket/*",
  "Condition": {"StringEquals": {"AWS:SourceArn": "arn:aws:cloudfront::123:distribution/DISTID"}}
}
```

### Cache behaviors

Each behavior maps a path pattern to an origin and cache policy:
| Path | Origin | Cache | Behavior |
|---|---|---|---|
| `/api/*` | ALB | No cache (TTL=0) | Forward all headers and cookies to ALB |
| `/*` (default) | S3 | CachingOptimized (24h TTL) | Cache based on `Accept-Encoding` |

CloudFront evaluates behaviors from most specific to least specific path pattern.

### WAF web ACL

A WAF web ACL is an ordered list of rules evaluated against each HTTP request. Rule actions: `Allow`, `Block`, `Count` (log but don't block).

**AWS Managed Rule Groups** provide pre-built protections:
- `AWSManagedRulesCommonRuleSet` — OWASP Top 10 (SQL injection, XSS, path traversal)
- `AWSManagedRulesKnownBadInputsRuleSet` — Log4j, Spring4Shell, etc.
- `AWSManagedRulesAmazonIpReputationList` — Known malicious IPs from AWS threat intelligence

**Custom rules**:
- Rate-based rule: block IPs making > N requests per 5 minutes (DDoS / brute force protection)
- IP set rule: allow only specific IP ranges (geo-restriction)

### AWS Shield

| Service | Protection | Cost |
|---|---|---|
| Shield Standard | Automatic L3/L4 DDoS protection | Free (included with CloudFront) |
| Shield Advanced | Enhanced DDoS, WAF credits, DDoS Response Team | $3,000/month |

Brewbase uses Shield Standard (included automatically with CloudFront) and WAF for L7 protection.

### Key terms

| Term | Definition |
|---|---|
| Distribution | A CloudFront deployment; has a unique *.cloudfront.net domain |
| Origin | The source CloudFront fetches content from (S3 bucket, ALB, EC2, custom HTTP) |
| Cache behavior | A path-pattern-to-origin mapping with cache policy, TTL, and header forwarding settings |
| OAC | Origin Access Control — SigV4-signed requests from CloudFront to S3; replaces OAI |
| TTL | Time To Live — how long CloudFront caches a response before fetching a fresh copy |
| WAF web ACL | An ordered list of WAF rules attached to CloudFront, ALB, API Gateway, or AppSync |
| Cache invalidation | A request to CloudFront to remove specific cached objects, forcing a re-fetch from the origin |
| Price class | Which subset of CloudFront edge locations to use; affects reach and cost |

## 5. Architecture and working principles

```mermaid
%% C17-D08 — ALB request flow (reference — see L16)
flowchart LR
    User["User\n(global)"]
    CloudFront["CloudFront\nDistribution\n(450+ edge locations)"]
    WAF["WAF Web ACL\n(managed rules + rate limit)"]
    S3Origin["S3 Bucket\nbrewbase-assets\n(OAC)"]
    ALBOrigin["ALB\n(API origin)"]
    CacheFront["Cache Behavior\n/*\nCachingOptimized"]
    CacheAPI["Cache Behavior\n/api/*\nTTL=0 (no cache)"]

    User -->|"HTTPS"| CloudFront
    CloudFront --> WAF
    WAF -->|"pass"| CacheFront
    WAF -->|"pass"| CacheAPI
    CacheFront -->|"cache miss: fetch"| S3Origin
    CacheAPI -->|"always fetch"| ALBOrigin
```

## 6. Real-world engineering examples

**Static asset caching eliminates S3 origin load**: The Brewbase frontend (React SPA) consists of 20 JS/CSS files totalling 2 MB. Without CloudFront, every user downloads these from S3 in Mumbai (ap-south-1). With CloudFront, the files are cached at the user's nearest edge location (e.g., London, Singapore, Sydney) after the first request. Subsequent requests are served from cache with sub-5ms latency and zero S3 origin requests. During a product launch with 10,000 concurrent users, S3 receives only the initial cache-miss requests (~50) instead of 10,000 × 20 = 200,000 requests.

**WAF rate limiting stops credential stuffing**: A bot network makes 50 requests per second to `POST /api/login` trying leaked credential pairs. The WAF rate-based rule blocks any IP exceeding 100 requests per 5 minutes. The first 100 requests are allowed; subsequent requests return 403. The rate limit resets after 5 minutes of inactivity from that IP. This stops the attack without blocking legitimate users.

## 7. Technical demonstration

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)
BUCKET="brewbase-assets-${ACCOUNT_ID}"

# Create a CloudFront OAC for the S3 bucket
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

# Create a WAF web ACL (must be in us-east-1 for CloudFront)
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
      "Name": "RateLimit",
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
        "MetricName": "RateLimit"
      }
    }
  ]' \
  --visibility-config \
    SampledRequestsEnabled=true,CloudWatchMetricsEnabled=true,MetricName=brewbase-waf \
  --query 'Summary.ARN' --output text \
  --profile brewbase-lab)
echo "WAF ACL: $WAF_ACL"

# Create the CloudFront distribution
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
echo "Distribution: $DIST_ID"
# Note: distributions take 5-10 minutes to deploy globally
```

## 8. Hands-on lab

See [LAB17 — Deploy CloudFront in front of the Brewbase S3 origin with WAF](../labs/LAB17_Deploy_CloudFront_with_WAF/README.md) for the full instructions.

Lab summary:
- Create an OAC and configure the S3 bucket policy to restrict access to CloudFront
- Create a WAF web ACL (us-east-1) with the AWS Managed Common Rule Set and a rate-based rule
- Create a CloudFront distribution with the S3 origin and WAF attached
- Upload a test HTML file to S3 and verify it is served via CloudFront (not directly from S3)
- Perform a cache invalidation

## 9. Common mistakes and troubleshooting
- **WAF web ACL must be in us-east-1 for CloudFront**: WAF web ACLs for CloudFront are global and must be created in `us-east-1` regardless of your workload region. WAF web ACLs for ALB or API Gateway are regional. Creating the web ACL in ap-south-1 and trying to attach it to CloudFront returns a resource not found error.
- **Not updating the S3 bucket policy after creating OAC**: creating an OAC does not automatically update the S3 bucket policy. You must add a bucket policy statement granting `cloudfront.amazonaws.com` GetObject access with the distribution ARN condition, otherwise CloudFront returns 403 from S3.
- **Cache invalidation costs money**: each cache invalidation path costs $0.005 (after the first 1000 free paths per month). For deployment-triggered invalidations, use a path like `/index.html` or `/v2/app.js` rather than `/*`, which invalidates all objects and costs proportionally.
- **Forgetting `Compress: true`**: CloudFront can automatically compress text-based assets (JS, CSS, HTML) with gzip/brotli before sending to the viewer. This reduces transfer size by 60-80%. It is not enabled by default; always set `Compress: true` on cache behaviors serving static assets.
- **Caching API responses**: if a cache behavior with TTL > 0 is applied to `/api/*`, CloudFront caches POST responses, authenticated user data, and dynamic content — serving the wrong data to different users. Always set TTL=0 (or use the `CachingDisabled` managed policy) for API and authenticated endpoints.

## 10. Best practices

- **Use managed cache policies**: AWS provides `CachingOptimized` (ID: 658327ea) for static assets and `CachingDisabled` (ID: 4135ea2d) for APIs. These handle Vary headers and compression correctly. Avoid creating custom cache policies for standard use cases.
- **Use OAC (not OAI) for S3 origins**: OAC is the current standard, supports SigV4 signing, and works with S3 object ownership settings. OAI is legacy and does not support SSE-KMS S3 buckets.
- **Enable real-time logging for security investigations**: CloudFront access logs have a 5-minute delay. Real-time logs (via Kinesis Data Streams) provide sub-minute latency for WAF and security investigations.
- **Use PriceClass_100 for cost savings**: if your users are primarily in North America and Europe, `PriceClass_100` excludes expensive edge locations in South America, Australia, and Asia, reducing egress costs while still serving most users from nearby edges.
- **Automate cache invalidation on deployment**: in the CI/CD pipeline, after uploading new frontend assets to S3, run `aws cloudfront create-invalidation --distribution-id $DIST_ID --paths /index.html /static/*` to ensure users get the latest version without waiting for TTL expiry.

## 11. Knowledge check

1. **What is a CloudFront origin, and can a distribution have more than one?**

<details><summary>Answer</summary>
An origin is the backend server or bucket that CloudFront fetches content from when it has no cached copy. A distribution can have multiple origins — for example, an S3 bucket for static files and an ALB for API requests. Each origin has a unique ID used by cache behaviors. Multiple origins allow a single CloudFront distribution to serve content from different backends based on URL path patterns, eliminating the need for multiple CDN distributions for different content types.
</details>

2. **What is Origin Access Control (OAC), and why should you use it instead of making the S3 bucket public?**

<details><summary>Answer</summary>
OAC is a CloudFront feature that allows signed (SigV4) requests to an S3 bucket, so the bucket can deny all direct access except from that specific CloudFront distribution. This provides two benefits: (1) security — users cannot bypass CloudFront and access S3 URLs directly, preventing cache bypass and direct origin attacks; (2) compliance — the S3 bucket remains private (Block Public Access enabled) while still serving content via CloudFront. Making the bucket public would expose all objects to anyone with the S3 URL and cannot restrict access to only CloudFront traffic.
</details>

3. **Why must WAF web ACLs for CloudFront be created in us-east-1?**

<details><summary>Answer</summary>
CloudFront is a global service: its control plane is in us-east-1 (Northern Virginia). CloudFront configuration, including WAF web ACL attachments, is managed via the CloudFront global API endpoint in us-east-1. WAF web ACLs attached to CloudFront are evaluated at the edge globally, but they must be created in us-east-1 because the CloudFront service's API and integration point are there. WAF web ACLs for regional services (ALB, API Gateway, AppSync) are created in the same region as those services.
</details>

4. **What is a cache invalidation, and what are the cost implications of using `/*`?**

<details><summary>Answer</summary>
A cache invalidation is a request to CloudFront to remove one or more cached objects from all edge locations, forcing the next request for each object to fetch a fresh copy from the origin. AWS provides 1,000 invalidation paths free per month; additional paths cost $0.005 each. Using `/*` counts as one path (a wildcard), which costs $0.005 after the free tier — but it also forces all objects in the cache to be re-fetched from the origin, increasing origin load. For deployments, prefer specific paths (`/index.html`, `/static/app.v2.js`) to minimize cost and origin load.
</details>

5. **A CloudFront cache behavior has TTL=0 (CachingDisabled). What happens when a user requests an API endpoint through CloudFront?**

<details><summary>Answer</summary>
With TTL=0, CloudFront forwards every request to the origin (the ALB) and does not cache the response. The user still benefits from CloudFront's TCP connection optimization (persistent connections to origin, TLS session reuse, faster last-mile via edge location), and the WAF web ACL still evaluates the request. CloudFront acts as a pass-through proxy for these requests, adding a small latency overhead (~5-10ms) compared to a direct ALB connection but providing WAF protection and DDoS mitigation at the edge.
</details>

6. **What is a WAF rate-based rule with `Limit=100` and `AggregateKeyType=IP`?**

<details><summary>Answer</summary>
This rule counts requests per 5-minute window per unique IP address. When an IP exceeds 100 requests in a 5-minute window, all subsequent requests from that IP are blocked (or counted, depending on the rule action) for the remainder of the 5 minutes. The counter resets after the 5-minute window passes. `AggregateKeyType=IP` means the rate is tracked per IP. Other aggregate key types: `FORWARDED_IP` (tracks the original IP from the X-Forwarded-For header, for use behind a proxy), `CUSTOMKEYS` (track on combinations of headers, query strings, etc.).
</details>

7. **What is the difference between `PriceClass_100` and `PriceClass_All`?**

<details><summary>Answer</summary>
`PriceClass_100` uses only the cheapest edge locations: North America and Europe. `PriceClass_200` adds more regions: Middle East, Africa, and select Asia-Pacific locations. `PriceClass_All` uses all 450+ edge locations globally, including South America, Australia, Japan, and India. `PriceClass_100` is significantly cheaper for egress (outbound data transfer rates are higher in regions like South America and Australia). If your users are primarily in North America and Europe, `PriceClass_100` saves 30–50% on egress without meaningful latency impact for those users.
</details>

8. **What does `Compress: true` do on a CloudFront cache behavior?**

<details><summary>Answer</summary>
When `Compress: true` is set, CloudFront automatically compresses (gzip or brotli) responses for supported content types (text/html, text/css, application/javascript, application/json, etc.) when the viewer sends `Accept-Encoding: gzip` or `Accept-Encoding: br` in the request. Compression happens at the edge — the origin sends uncompressed content, and CloudFront compresses it before serving. This reduces transfer size by 60-80% for text assets, lowering egress costs and improving page load time. It is not enabled by default; always set it for cache behaviors serving static text assets.
</details>

## 12. Practical assignment

1. Create an OAC for the `brewbase-assets-<account-id>` bucket
2. Update the bucket policy to allow CloudFront GetObject via OAC
3. Create a WAF web ACL (us-east-1) with the Common Rule Set and a 100-request/5min rate limit
4. Create a CloudFront distribution pointing to the S3 bucket with the WAF attached
5. Upload `/index.html` to S3 and verify it is served via the CloudFront URL (not the S3 URL)

## 13. Lesson summary

- CloudFront distributions have multiple origins; cache behaviors map URL patterns to origins with TTL and compression settings
- OAC restricts S3 origin access to only the CloudFront distribution via SigV4-signed requests
- WAF web ACLs for CloudFront must be created in us-east-1; they evaluate rules against every request at the edge
- Cache invalidation forces re-fetch from origin; use specific paths over `/*` to control cost
- Use `CachingDisabled` behavior (TTL=0) for API endpoints to pass requests to the origin while still applying WAF protection

## 14. Further learning

- [CloudFront Developer Guide](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/)
- [Origin Access Control](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/private-content-restricting-access-to-s3.html)
- [AWS WAF Developer Guide](https://docs.aws.amazon.com/waf/latest/developerguide/)
- [AWS Managed Rule Groups](https://docs.aws.amazon.com/waf/latest/developerguide/aws-managed-rule-groups-list.html)
- [CloudFront Pricing](https://aws.amazon.com/cloudfront/pricing/) — Price classes and data transfer rates
