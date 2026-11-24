# C17-L02 — IAM: users, groups, roles and policies: Knowledge Check Hints

**Q1 hint:** Remember the evaluation order: explicit deny beats any allow. What type of statement is in the bucket policy, and where does that fit in evaluation?

**Q2 hint:** IAM conditions use an implicit AND between condition operators. You need one condition for the resource tag and one for the authentication method.

**Q3 hint:** Effective permissions = intersection of identity policy AND permissions boundary. What is the intersection of the set {EC2 actions} and the set {S3 actions}?

**Q4 hint:** Launching an instance with an instance profile involves passing a role to EC2. What specific IAM action covers "passing a role to a service"?

**Q5 hint:** Think about credential lifetime (long-lived vs short-lived), where users are managed, and what infrastructure is required for each approach.

**Q6 hint:** The `EvalDecision` field tells you the result, and `MatchedStatements` tells you what policy caused it. What field in `MatchedStatements` identifies the policy type?

**Q7 hint:** If you can create a role and attach any policy to it, what policy could you attach to give yourself unlimited access? How does a boundary prevent this chain?

**Q8 hint:** `iam:*` means every IAM action. Which IAM actions could allow someone to give themselves more permissions than they currently have?
