# C17-L05 — Troubleshooting: five IAM denials: Knowledge Check Hints

**Q1 hint:** The IAM identity policy allows `s3:*` — so the identity policy is not the problem. What other policy layers sit between the identity and the S3 bucket?

**Q2 hint:** `iam:PassRole` is a separate IAM action from `ec2:RunInstances`. Which IAM statement format is needed, and what condition tightens it to only EC2?

**Q3 hint:** `aws:SecureTransport` checks the transport layer, not certificate validity. What client configuration could force HTTP instead of the default HTTPS?

**Q4 hint:** KMS has a unique exception to the normal IAM evaluation model. What is the one AWS service where even `AdministratorAccess` does not automatically grant access?

**Q5 hint:** Some `AccessDenied` errors include an `encoded message` field in the response. What CLI command decodes it, and what permission does the caller need to run it?

**Q6 hint:** `NumericLessThan: 3600` means the MFA age must be less than 3600 seconds. What happens to the condition after exactly one hour?

**Q7 hint:** CloudTrail records who, what, when, and from where. It does not always identify which specific policy caused a denial. What two fields narrow down the failing request's context?

**Q8 hint:** Proving a fix works requires more than a successful simulator result. What confirms the fix is active in the live AWS API, not just simulated?
