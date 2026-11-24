# L32 Knowledge Check — Hints

**C17-L32 — Security hardening and compliance**

---

**Q1.** CloudTrail records *events* (API calls). Config records *state* (resource configurations). Which one would you use to answer "was this RDS instance encrypted last Tuesday?" vs. "who created this RDS instance?"

**Q2.** CryptoCurrency findings are high-severity (7.0+). Your first priority is to stop the bleeding before investigating. What do you do to an instance you suspect is compromised before you start forensics?

**Q3.** SSRF typically exploits a web server that follows HTTP redirects. The attacker redirects the request to `169.254.169.254`. Why can a GET redirect exploit IMDSv1 but not IMDSv2?

**Q4.** GuardDuty publishes findings to EventBridge. What service do you use to match events by severity and route them to an SNS topic?

**Q5.** Access Analyzer looks at resource-based policies. If an S3 bucket policy says `"Principal": "*"`, Access Analyzer considers this accessible from outside the account. What is the finding severity, and what does it recommend?

**Q6.** Security Hub's FSBP standard scores the account like a percentage. What two inputs make up the percentage: what counts as "passing" and what counts as "total"?

**Q7.** Account-level S3 public access blocking is set at the account level, not the bucket level. What AWS service and what API call sets it at the account scope?

**Q8.** A GuardDuty finding says "this is happening right now." A Config finding says "this configuration is wrong." What is the urgency difference, and what kind of response does each require?
