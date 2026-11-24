# C17-L13 — S3: buckets, policies, versioning and lifecycle: Knowledge Check Answers

1. **Global uniqueness**: S3 bucket names are globally unique across all AWS accounts and regions (single global namespace). It matters because bucket names appear in DNS-based URLs; name conflicts cause 409 errors. Best practice: suffix with account ID.

2. **BlockPublicPolicy**: Prevents any bucket policy granting `Principal: "*"` from being saved — the PutBucketPolicy call is rejected. This is the strongest protection: the misconfiguration cannot be stored, unlike `IgnorePublicAcls` which allows the policy but ignores public grants at request time.

3. **Versioned delete**: `aws s3 rm` on a versioned bucket creates a delete marker, not a true deletion. The original version remains. To recover: delete the delete marker by its version ID with `aws s3api delete-object --version-id <DM_ID>`.

4. **30-day minimum for IA**: Objects must stay in Standard at least 30 days before transitioning to Standard-IA or One Zone-IA because S3 charges a 30-day minimum storage fee for IA classes. No minimum for Intelligent-Tiering or Glacier transitions from Standard.

5. **CRR and existing objects**: Zero existing objects are replicated. CRR only copies objects written after the rule is created. Use S3 Batch Replication to replicate existing objects.

6. **Presigned URL permissions**: Determined by the IAM role/user that created the URL at the time of the request. If that principal's permissions are revoked after the URL is created, the URL stops working immediately.

7. **VPC endpoint restriction**: Use a Deny statement with `aws:SourceVpce` (specific endpoint ID) or `aws:SourceVpc` (any endpoint in a VPC). Deny all S3 actions where this condition is not met, forcing all traffic through the VPC gateway endpoint.

8. **SSE-S3 vs SSE-KMS**: SSE-S3 is free, fully managed by AWS, no audit trail. SSE-KMS uses a CMK with CloudTrail audit of every key use, cross-account key policies, and MFA deletion protection; costs $0.03/10,000 KMS API calls. Use SSE-KMS for sensitive data or compliance requirements.
