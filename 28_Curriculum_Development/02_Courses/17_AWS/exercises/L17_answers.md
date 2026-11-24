# C17-L17 — CloudFront and WAF: Knowledge Check Answers

1. **Multiple origins**: An origin is the backend CloudFront fetches from (S3, ALB, EC2, custom HTTP). A distribution can have multiple origins; each has a unique ID referenced by cache behaviors. This allows one distribution to serve static files from S3 and API requests from an ALB based on URL patterns.

2. **OAC vs public S3**: OAC lets CloudFront sign requests to S3 with SigV4; the S3 bucket policy restricts access to only that CloudFront distribution. Users cannot bypass CloudFront or access the S3 URL directly. Making the bucket public exposes all objects to anyone with the S3 URL — no bypass protection.

3. **WAF web ACL in us-east-1 for CloudFront**: CloudFront's control plane and integration point are in us-east-1. WAF web ACLs attached to CloudFront are managed via that global endpoint. WAF web ACLs for regional services (ALB, API Gateway) go in the same region as those services.

4. **Cache invalidation cost with `/*`**: 1,000 invalidation paths free per month; $0.005 per additional path. `/*` is one path ($0.005 after free tier), but it forces all cached objects to be re-fetched. Use specific paths (`/index.html`, `/static/*`) to minimize origin load.

5. **TTL=0 (CachingDisabled) behavior**: CloudFront forwards every request to the origin without caching. The user still benefits from TCP optimization and TLS session reuse at the edge. The WAF web ACL still evaluates every request. CloudFront adds ~5-10ms latency vs direct ALB but provides edge-level WAF protection.

6. **Rate-based rule (Limit=100, AggregateKeyType=IP)**: Counts requests per 5-minute window per unique IP. When an IP exceeds 100 requests in 5 minutes, subsequent requests are blocked. The counter resets after the 5-minute window. `IP` aggregates by source IP; `FORWARDED_IP` uses the X-Forwarded-For header (behind a proxy).

7. **PriceClass_100 vs PriceClass_All**: `PriceClass_100` = North America and Europe only (cheapest edge locations). `PriceClass_All` = all 450+ locations including South America, Australia, India. `PriceClass_100` saves 30-50% on egress for workloads with users primarily in NA/EU.

8. **`Compress: true`**: CloudFront automatically compresses supported content types (HTML, CSS, JS, JSON) with gzip/brotli when the viewer sends `Accept-Encoding`. Compression reduces transfer size by 60-80%. Happens at the edge, not at the origin. Not enabled by default.
