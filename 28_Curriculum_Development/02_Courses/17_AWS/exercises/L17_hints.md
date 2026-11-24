# C17-L17 — CloudFront and WAF: Knowledge Check Hints

**Q1 hint:** A distribution can serve different content from different backends. For example, images from S3, API from an ALB. How does CloudFront know which backend to use for each path?

**Q2 hint:** OAC restricts *who* can access the S3 bucket. If CloudFront is the only allowed principal, what happens when a user tries to access the S3 URL directly?

**Q3 hint:** CloudFront is a *global* service — it doesn't belong to any single region. Where is the CloudFront API endpoint? WAF web ACLs attached to CloudFront need to be accessible from that endpoint.

**Q4 hint:** An invalidation path is a string that can include wildcards. `/*` is one path. `/*.html` is one path. How does the per-path charge work, and what does `/*` force every cached object to do?

**Q5 hint:** TTL=0 means CloudFront caches for 0 seconds. Does it still forward the request? Does the WAF web ACL still apply to it?

**Q6 hint:** "Rate-based" = block after a threshold is exceeded within a time window. What is the WAF time window for rate-based rules? What happens to requests after the threshold is exceeded?

**Q7 hint:** CloudFront has three price classes. What determines which class you should choose? How does choosing fewer edge locations affect latency for users outside the included regions?

**Q8 hint:** Compression reduces file size before transfer. Where does CloudFront compress — at the origin or at the edge? Does the origin server need to be configured for this to work?
