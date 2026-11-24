# L32 Knowledge Check — Answers

**C17-L32 — Security hardening and compliance**

---

**Q1.** CloudTrail records API call history ("what happened, who called what"). Config records resource configuration state over time ("what is the current state, is it compliant"). Config uses CloudTrail as input but evaluates compliance rules; CloudTrail is an audit log, not a compliance evaluator.

**Q2.** The instance is compromised and mining cryptocurrency. Response: (1) quarantine (apply deny-all security group); (2) snapshot for forensics; (3) investigate how compromise occurred (SSM logs, CloudTrail); (4) terminate and replace from clean AMI.

**Q3.** IMDSv2 requires a session token obtained via a PUT request with a custom header. SSRF typically exploits GET redirects — it cannot perform PUT requests and therefore cannot obtain the token. The hop limit of 1 also blocks token retrieval via proxy or container boundaries.

**Q4.** Amazon EventBridge. Create a rule with pattern `{"source":["aws.guardduty"],"detail-type":["GuardDuty Finding"],"detail":{"severity":[{"numeric":[">=",7.0]}]}}`. Target: SNS topic → PagerDuty / Slack.

**Q5.** Access Analyzer generates a finding type `S3Bucket`, status `ACTIVE`, access level `Public`. It shows the bucket is publicly accessible and recommends removing the `*` principal from the bucket policy.

**Q6.** FSBP checks core security controls: IAM (MFA, password policy, root usage), EC2 (IMDSv2, SG rules), S3 (block public access, encryption, logging), RDS (Multi-AZ, encryption, no public), CloudTrail (multi-region, log validation), CloudWatch (root login alarms). Score = passing controls / total applicable controls.

**Q7.** `aws s3control put-public-access-block --account-id $ACCOUNT_ID --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true`. Overrides bucket-level settings; prevents any bucket from becoming public regardless of bucket policy or ACL.

**Q8.** GuardDuty finding = detected malicious/anomalous behaviour (active threat, requires incident response). Config NON_COMPLIANT = configuration violates a compliance rule (misconfiguration, requires a configuration fix). GuardDuty is threat-driven and time-sensitive; Config is compliance-driven and can be remediated during normal operations.
