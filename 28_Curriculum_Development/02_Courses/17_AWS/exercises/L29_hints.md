# L29 Knowledge Check — Hints

**C17-L29 — AWS Organizations and SCPs**

---

**Q1.** Both an SCP and an IAM policy must permit an action for it to succeed. What happens when one allows but the other denies? What is the difference between "allow" and "not deny"?

**Q2.** The root user of an AWS account is usually omnipotent. Does that change when the account is a member of an Organization with SCPs?

**Q3.** IAM is a global service — when you call `aws iam create-user`, which region does the request go to? How does that affect a region-lock SCP that uses `aws:RequestedRegion`?

**Q4.** Think about how tags applied to an OU affect child accounts. If a parent OU has a Deny SCP, do accounts in a *nested* child OU also get that Deny?

**Q5.** Control Tower's value is "set up a landing zone without doing it all by hand." What are the two special accounts it creates beyond the management account, and what does each hold?

**Q6.** When AWS calculates S3 tiered pricing, does it look at each account separately or at the organization as a whole? What does that mean for a small account with low usage?

**Q7.** To know what SCPs apply to an account, you need SCPs directly on the account AND SCPs on every parent OU up to Root. What API call lets you traverse the parent chain?

**Q8.** A "guardrail" is Control Tower's word for either an SCP or a Config rule. Some cannot be turned off — what category are those?
