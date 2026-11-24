# C17-L01 — The AWS account, the Free plan and spend controls: Knowledge Check Answers

**Q1.** What is the primary security risk of using the root user for daily AWS operations?
**A.** The root user cannot be restricted by IAM policies, permissions boundaries, or SCPs. Any action taken with the root user bypasses all IAM controls. A compromised root user gives an attacker unlimited access to all AWS services and billing. Even well-intentioned mistakes made as root (like a wildcard delete) have no guardrails.

**Q2.** You run `aws sts get-caller-identity` and see `"Arn": "arn:aws:iam::123456789012:root"`. What should you do before continuing?
**A.** Stop and create an IAM user or role for CLI use. The root user should not be used for CLI operations. Create an IAM user with appropriate permissions, generate access keys for that user (not root), reconfigure the CLI profile, and verify the ARN no longer shows `:root`.

**Q3.** Your AWS Free plan account has USD 150 in credits remaining but it has been 7 months since sign-up. What happens to those credits?
**A.** The credits expire. The Free plan provides credits for up to 6 months. After 6 months, the credits are forfeited regardless of remaining balance and the account is billed at Paid plan rates. Always Free services continue to be free, but anything that was drawing on credits now costs money.

**Q4.** You set a USD 10 budget with an alert at 100% actual spend. It is the 28th of the month and your forecast shows USD 15 spend by month end, but you have only received one alert at USD 10. Why?
**A.** You configured only an actual spend alert, not a forecast alert. A forecast alert would have fired earlier when the forecast crossed the threshold. Add a notification with `NotificationType: FORECASTED` and `Threshold: 100` to catch projected overruns before they become actual spend.

**Q5.** A colleague says "just use the default VPC — it already exists and is configured for us." What is the security risk and what do you tell them?
**A.** The default VPC has all subnets configured as public (auto-assign public IPs enabled) and the main route table sends all traffic to an internet gateway. Any instance launched in the default VPC gets a public IP by default and is reachable from the internet (subject to security groups). For Brewbase, this means the database tier could inadvertently be publicly addressable. Use a custom VPC with private subnets for all non-web tiers.

**Q6.** What is the difference between an AWS Budgets alert and a Budget Action?
**A.** An alert sends a notification (email or SNS) when a threshold is crossed, but takes no action. A Budget Action can apply an IAM policy, attach an SCP, or run an SSM Automation document automatically when the threshold is met — for example, applying a Deny-All policy to the lab IAM role to stop further spending. Alerts inform; Actions intervene. Budget Actions are covered in C17-L30.

**Q7.** You are choosing between `ap-south-1` and `me-south-1` for your Brewbase lab region. What AWS-specific factor should you check before deciding?
**A.** Check the number of Availability Zones in each region. Multi-AZ architectures (ALB, Auto Scaling, RDS Multi-AZ) require at least two AZs, and three AZs give better resilience. Some newer or smaller AWS regions have only two AZs. Run `aws ec2 describe-availability-zones --region me-south-1 --query 'AvailabilityZones[*].ZoneName'` to check. This course requires at least three AZs. Also check whether the services you plan to use (EKS, Fargate, etc.) are available in that region.

**Q8.** A new AWS sign-up offers you a "project spend limit" rather than the classic budget flow. How does a project spend limit differ from an AWS Budget?
**A.** A project spend limit (from AWS's new project-based sign-up rolling out since September 2026) pauses resources when the limit is hit, preventing further spend automatically. An AWS Budget only sends alerts and optionally applies a Budget Action you configure. The spend limit is more automatic but also means your resources stop running, which may affect availability. Both are useful; the choice depends on whether you want automatic pausing or controlled notification.
