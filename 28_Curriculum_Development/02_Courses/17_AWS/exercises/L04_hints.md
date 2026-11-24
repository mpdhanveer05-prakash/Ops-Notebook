# C17-L04 — Many accounts: Organizations, SCPs and landing zones: Knowledge Check Hints

**Q1 hint:** SCPs only restrict — they never grant. What is the intersection of "all S3 actions" and "only GetObject and ListBucket"?

**Q2 hint:** IAM is a global service, not region-specific. Does a region condition apply to global services when `Action: "*"` is used?

**Q3 hint:** SCPs override even the most powerful identities inside a member account. Who sits outside the SCP's scope?

**Q4 hint:** One targets an individual identity within one account. The other targets all identities across multiple accounts. At what level does each operate?

**Q5 hint:** Think about what SCPs cannot restrict. If a workload is compromised in an account that is exempt from SCPs, what could an attacker do?

**Q6 hint:** Free plan credits are associated with the account's billing tier. What billing tier does joining an Organization impose?

**Q7 hint:** Account Factory automates what would otherwise be a multi-step manual account setup process. What is its main value proposition?

**Q8 hint:** Tag policies and SCPs are different tools. Which one has the ability to deny API calls based on request attributes?
