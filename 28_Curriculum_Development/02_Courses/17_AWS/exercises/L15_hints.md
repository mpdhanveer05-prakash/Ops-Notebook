# C17-L15 — CloudTrail, Config and AWS Security Hub: Knowledge Check Hints

**Q1 hint:** CloudTrail has two categories of events by default status. Which category covers API calls that change AWS infrastructure? Is it free?

**Q2 hint:** Log file validation creates a *cryptographic chain* of hashes. What does it verify? What attack does it defend against?

**Q3 hint:** A management event changes the *resource itself*. A data event accesses *data inside* a resource. Which event would fire when an engineer creates an S3 bucket? Which would fire when a customer downloads a file from it?

**Q4 hint:** AWS Config is an auditing tool, not an enforcement tool. What do you need to add to Config to automatically fix a non-compliant resource? What AWS service prevents the misconfiguration from being created in the first place?

**Q5 hint:** CloudTrail Insights analyzes *patterns* in API calls, not individual events. What kind of anomaly does it detect? How does it differ from GuardDuty, which also detects threats?

**Q6 hint:** Security Hub's FSBP score is a percentage. What is the numerator and denominator of this percentage? A score of 72 means how many controls pass?

**Q7 hint:** `userIdentity.type: "AssumedRole"` means temporary credentials were used. Which IAM construct provides temporary credentials to an EC2 instance?

**Q8 hint:** IAM is a *global* AWS service. Where are IAM API calls physically logged? What type of CloudTrail trail ensures you capture these calls regardless of which region you work in?
