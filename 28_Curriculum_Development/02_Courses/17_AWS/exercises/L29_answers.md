# L29 Knowledge Check — Answers

**C17-L29 — AWS Organizations and SCPs**

---

**Q1.** Effective permission = IAM policy allows AND SCP allows. SCP defines the maximum boundary — it restricts, not grants. If an SCP denies an action, no IAM policy can allow it, not even root. If an SCP allows but no IAM policy grants, the action is still denied.

**Q2.** Yes to both. SCPs apply to all IAM principals in a member account including the root user. The exception: the Management (payer) account is not subject to SCPs.

**Q3.** Global services (IAM, STS, Route 53, CloudFront) don't have a regional endpoint — `aws:RequestedRegion` returns no value or `us-east-1`. Without global service exceptions in the `NotAction` list, the region-lock SCP would deny all IAM, Route 53, and CloudFront calls.

**Q4.** An OU is a logical grouping of accounts. SCPs on an OU apply to all accounts in that OU and all nested OUs recursively, enabling hierarchical governance without attaching the same SCP to every account.

**Q5.** Control Tower provisions: (1) Log Archive account (aggregated CloudTrail and Config logs); (2) Audit account (read-only cross-account access); (3) organization-wide CloudTrail and Config; (4) mandatory guardrails (SCPs + Config rules); (5) Account Factory for vending new accounts.

**Q6.** Consolidated billing aggregates usage across all accounts for volume discounts. Combined S3/EC2 usage earns lower per-unit rates. Savings Plans and Reserved Instances purchased in one account apply across the organization.

**Q7.** (1) `list-policies-for-target --target-id <ACCOUNT_ID> --filter SERVICE_CONTROL_POLICY` for directly attached SCPs; (2) `list-parents` traces OU hierarchy for inherited SCPs; (3) the Organizations console "Effective policies" view shows the combined result.

**Q8.** Mandatory guardrails are always enabled and cannot be disabled (e.g., "Disallow CloudTrail changes"). Optional guardrails can be enabled/disabled per OU (e.g., "Disallow public RDS"). Strongly recommended guardrails are optional but marked high-priority.
