# C17-L01 — The AWS account, the Free plan and spend controls: Knowledge Check Hints

**Q1 hint:** Think about what IAM policies, SCPs, and permissions boundaries can do — and what entity they cannot affect.

**Q2 hint:** The ARN format `arn:aws:iam::ACCOUNT_ID:root` specifically identifies the root user, not an IAM user or role. What CLI operations should root never perform?

**Q3 hint:** Free plan credits have a time limit that is independent of the credit balance remaining.

**Q4 hint:** AWS Budgets has two distinct notification types — one based on what you have already spent and one based on what AWS predicts you will spend.

**Q5 hint:** Look at the default VPC's subnet settings and main route table. What does "auto-assign public IPv4" mean for the instances you launch?

**Q6 hint:** Think about the difference between being told something has happened versus having the system automatically respond.

**Q7 hint:** AWS regions vary in the number of AZs they contain. What is the minimum number of AZs required to build a true multi-AZ architecture with an ALB and RDS Multi-AZ?

**Q8 hint:** The key difference is what happens when the limit is reached — does it notify, or does it act?
