# C17-L02 — IAM: users, groups, roles and policies: Knowledge Check Answers

**Q1.** A developer's IAM user has an identity policy that allows `s3:PutObject` on the `brewbase-menu` bucket. The bucket policy denies `s3:PutObject` from any principal without the condition `aws:SecureTransport: true`. The developer runs `aws s3 cp image.jpg s3://brewbase-menu/ --no-verify-ssl`. What is the result?
**A.** Denied. The bucket policy is a resource-based policy with an explicit deny for requests where `aws:SecureTransport` is false (which is the case for `--no-verify-ssl`). An explicit deny in any policy overrides any allow, regardless of the identity policy. The developer must use HTTPS (the default for the CLI, without `--no-verify-ssl`) for the action to succeed.

**Q2.** Write a condition that allows `ec2:TerminateInstances` only when the instance has the tag `Env=lab` and the caller has authenticated with MFA.
**A.**
```json
"Condition": {
  "StringEquals": {
    "ec2:ResourceTag/Env": "lab"
  },
  "Bool": {
    "aws:MultiFactorAuthPresent": "true"
  }
}
```
Both conditions must be true (implicit AND). Instances tagged `Env=prod` or requests without MFA are denied.

**Q3.** A role has an identity policy with `Allow ec2:*` and a permissions boundary with `Allow s3:*`. What can the role actually do?
**A.** Nothing. The effective permissions are the intersection of the identity policy and the permissions boundary. The identity policy allows only EC2 actions; the boundary allows only S3 actions. Their intersection is empty — no actions are allowed by both. This is a common trap when setting boundaries: they must include the actions the role needs to perform.

**Q4.** What is the minimum set of permissions a Brewbase admin user needs to launch an EC2 instance with an instance profile (the `brewbase-instance-role`)?
**A.** At minimum: `ec2:RunInstances` (with appropriate resource constraints), `iam:PassRole` on the specific instance role ARN, and permissions to describe the VPC, subnets, and security groups (`ec2:Describe*`). Without `iam:PassRole`, the launch fails with "not authorized to perform iam:PassRole on resource arn:aws:iam::ACCOUNT:role/brewbase-instance-role".

**Q5.** What is the difference between IAM Identity Center and IAM users for human AWS access?
**A.** IAM Identity Center provides centralised sign-in through an access portal, issues short-lived credentials (1-8 hours by default), integrates with corporate identity providers (Azure AD, Okta, etc.), and manages access across multiple accounts from a single place. IAM users have long-lived credentials (passwords and access keys) that must be rotated manually, exist per-account, and have no central portal. IAM Identity Center is preferred for all human access in production. Important: IdC requires an AWS Organization, which upgrades a Free plan account.

**Q6.** You run `aws iam simulate-principal-policy` and the result is `EvalDecision: explicitDeny`. Which policy type most likely caused this?
**A.** An explicit deny can come from any policy type: a Deny statement in the identity policy, the resource-based policy, a permissions boundary, or an SCP. The simulator output includes `MatchedStatements` which lists the specific statement that caused the deny. Check `MatchedStatements[*].SourcePolicyType` to identify whether it was an IAM policy, an SCP, a permissions boundary, or another type.

**Q7.** A new engineer creates an IAM role with `iam:CreateRole` and `iam:AttachRolePolicy` in their identity policy. What privilege escalation risk does this create, and how do permissions boundaries mitigate it?
**A.** With `iam:CreateRole` and `iam:AttachRolePolicy`, the engineer can create a role with `AdministratorAccess`, then assume that role to gain full account access — bypassing their own more restricted identity policy. A permissions boundary on the engineer's user caps their effective permissions. If the boundary excludes `iam:*`, the roles they create also cannot exceed the boundary (the boundary applies to users and roles they create when you configure it properly), preventing escalation.

**Q8.** IAM Access Analyzer reports a `SECURITY_WARNING` on this statement: `{"Effect": "Allow", "Action": "iam:*", "Resource": "*"}`. Why, and what would you change?
**A.** `iam:*` on `*` grants the role the ability to create users, roles, and policies with any permissions — including `AdministratorAccess` — enabling privilege escalation. Access Analyzer flags this as a security warning because IAM administrative actions are high-risk. The fix depends on the use case: for a CI/CD pipeline that creates roles, scope to specific actions (`iam:CreateRole`, `iam:AttachRolePolicy`) with resource ARN conditions (e.g. `arn:aws:iam::*:role/brewbase-*`). For read-only audit use, allow only `iam:List*` and `iam:Get*`.
