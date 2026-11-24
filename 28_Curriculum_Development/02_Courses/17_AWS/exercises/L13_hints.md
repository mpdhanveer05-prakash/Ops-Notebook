# C17-L13 — S3: buckets, policies, versioning and lifecycle: Knowledge Check Hints

**Q1 hint:** S3 bucket names become part of a URL hostname. What constraint does the DNS system impose on hostname uniqueness?

**Q2 hint:** `BlockPublicPolicy` stops the bad bucket policy from being *saved*. `IgnorePublicAcls` allows saving but ignores it at runtime. Which is stronger protection?

**Q3 hint:** On a versioning-enabled bucket, what does the S3 API actually do when you call DeleteObject without a version ID? Is the object data removed from storage?

**Q4 hint:** S3 Standard-IA charges a minimum 30-day storage fee regardless of how long an object was actually stored. If you transition after 10 days, how many days do you effectively pay for?

**Q5 hint:** CRR processes the replication queue — objects uploaded *after* the rule was created. What about the 50,000 objects that existed before the rule? Is there a separate feature for those?

**Q6 hint:** A presigned URL is a signed, time-limited credential. The signature covers the signer's identity at creation time. What happens to the URL's validity if the signer's IAM permissions are revoked later?

**Q7 hint:** You want to enforce that all S3 requests come from a specific network path. Which IAM condition key identifies the VPC endpoint a request arrived through?

**Q8 hint:** Both SSE-S3 and SSE-KMS encrypt data at rest. The key difference is *who controls the key* and what *audit trail* exists. When would you need to prove in a compliance audit that a specific user accessed data?
