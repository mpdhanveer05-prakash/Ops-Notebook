# C17-L15 — CloudTrail, Config and AWS Security Hub: Knowledge Check Answers

1. **Management events**: Record control-plane API calls that create/modify/delete AWS resources (e.g., `ec2:RunInstances`, `iam:CreateRole`). Yes, they are logged by default in every new trail. The first trail per account is free for management events. Data events (S3 GetObject, Lambda Invoke) are not logged by default.

2. **`--enable-log-file-validation`**: Creates hourly digest files with SHA-256 hashes of all log files in that period, chained cryptographically. The `aws cloudtrail validate-logs` command detects any log tampering. Without it, you cannot prove log integrity if the S3 bucket is compromised.

3. **Management vs data event examples**: Management event = `s3:CreateBucket` (creates infrastructure). Data event = `s3:GetObject` (accesses data inside an existing resource). Data events are high-volume and cost $0.10/100K events; they are not logged by default.

4. **NON_COMPLIANT doesn't stop the instance**: Config rules are evaluative, not preventive. They detect and report misconfiguration but do not modify, stop, or terminate resources. Auto-remediation requires explicitly configuring an SSM Automation document on the rule. SCPs and IAM prevent misconfigurations before they happen.

5. **CloudTrail Insights**: Uses ML to detect unusual API call volumes or error rates. Example: `ec2:RunInstances` spikes from 10/hr to 500/hr. Not enabled by default; costs $0.35/100K events analyzed. Useful for credential compromise detection but slower than GuardDuty.

6. **FSBP score**: Score = (passed controls / applicable controls) × 100. A score of 100 = all controls pass. Each control is weighted equally. Per-account and per-region; Security Hub can roll up to the management account in an Organization.

7. **AssumedRole identity**: The API call was made by temporary credentials from assuming the IAM role `orders-api-role`. Typically an EC2 instance profile or Lambda execution role. The `sessionIssuer.arn` identifies the role; the session name in the ARN identifies the specific instance/function invocation.

8. **Multi-region trail for IAM**: IAM API calls are routed to us-east-1 regardless of your working region. A single-region trail in ap-south-1 would miss all IAM events. A multi-region trail captures events in all regions including global services (IAM, STS, CloudFront), leaving no audit gaps.
