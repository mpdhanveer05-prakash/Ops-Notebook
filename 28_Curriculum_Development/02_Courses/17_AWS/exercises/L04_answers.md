# C17-L04 — Many accounts: Organizations, SCPs and landing zones: Knowledge Check Answers

**Q1.** Brewbase's staging account has an IAM role with `s3:*` permission. The parent OU has an SCP that allows only `s3:GetObject` and `s3:ListBucket`. What can the role actually do?
**A.** Only `s3:GetObject` and `s3:ListBucket`. SCPs restrict what can be allowed — the effective permission is the intersection of the SCP and the IAM policy.

**Q2.** You attach a region restriction SCP using `"Action": "*"` with a region condition denying outside `ap-south-1`. A developer tries `aws iam create-role`. What happens?
**A.** The action is denied. IAM is global and not region-scoped, but `Action: "*"` includes `iam:*`. The fix is to use `NotAction` with global services listed.

**Q3.** A developer runs `aws cloudtrail delete-trail`. The root OU has an SCP with `"Effect": "Deny", "Action": "cloudtrail:DeleteTrail"`. Who can override this deny?
**A.** Nobody in the member account can override a Deny in an SCP — not even the account root user. Only the management account administrator who manages the organization can remove the SCP.

**Q4.** What is the difference between a Service Control Policy (SCP) and an IAM permissions boundary?
**A.** A permissions boundary restricts a specific IAM user or role within a single account. An SCP restricts all identities in all accounts in the affected OU. SCPs affect the account as a whole; permissions boundaries affect individual identities.

**Q5.** Why should the management account not be used to run Brewbase workloads?
**A.** SCPs do not apply to the management account. A compromised workload there has access to full organizational controls, consolidated billing, and the ability to modify or remove SCPs from all member accounts.

**Q6.** You join a Free plan AWS account to an AWS Organization. What happens to your Free plan credits?
**A.** Credits are forfeited. Joining an AWS Organization upgrades the Free plan account to the Paid plan and forfeits any remaining credits. All future usage is billed at Paid plan rates.

**Q7.** What is Control Tower's Account Factory and when would Brewbase use it?
**A.** Account Factory provisions new AWS accounts with the organization's baseline configuration automatically applied: proper OU placement, SSO access, logging enabled, and guardrails active from creation. Brewbase uses it when creating new developer sandbox accounts or new environment accounts.

**Q8.** A tag policy requires the tag `Project=brewbase` on all EC2 instances. A developer launches an instance without the tag. Is the launch denied?
**A.** No. Tag policies enforce tag consistency and report non-compliance but do not block resource creation by default. To block creation without required tags, use an SCP or IAM condition checking `aws:RequestTag/Project`.
