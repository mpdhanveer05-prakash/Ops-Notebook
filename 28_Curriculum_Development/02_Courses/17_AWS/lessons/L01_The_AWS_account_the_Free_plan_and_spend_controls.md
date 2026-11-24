---
id: C17-L01
title: "The AWS account, the Free plan and spend controls"
course: C17
module: C17-M1
lesson_number: 1
status: draft
validated_on: null
level: beginner
type: hands-on
estimated_minutes: 105
---

## 1. Lesson introduction

Before Brewbase runs a single server on AWS, the account itself must be a secure foundation. An AWS account is not just a billing container — it is the strongest isolation boundary in the entire platform. Every resource you create, every IAM policy you write, and every security control you apply lives inside one account. Getting this boundary right from the start prevents the most common and most expensive AWS mistakes: a compromised root user, a runaway workload that costs thousands of dollars overnight, and credentials with far more power than any single person should have.

In this lesson you will walk through the first actions every AWS engineer should take when opening an account for Brewbase: locking down the root user, understanding the difference between the Free plan and the Paid plan, creating a spend control before any resource exists, and configuring the AWS CLI so you can work programmatically with short-lived credentials. These steps take about an hour in a real account and are the foundation everything else in C17 builds on.

By the end of this lesson you will have a secure account baseline, a budget that alerts you before you overspend, and a working CLI profile — all without deploying a single compute resource.

## 2. Prerequisites

- Completed C16 Cloud Fundamentals (especially C16-L04 on cloud account concepts)
- An AWS account (Free plan is sufficient for this lesson)
- AWS CLI v2 installed locally, or access to AWS CloudShell in the console
- Basic familiarity with the Linux/Mac terminal or Windows PowerShell

## 3. Learning objectives

- Secure a new AWS account by protecting the root user with MFA and removing it from daily use
- Explain the Free plan versus the Paid plan, credits, Always Free services and what happens when the Free plan ends
- Create a budget (or project spend limit) with actual and forecast alerts before any resource exists
- Configure the AWS CLI with short-lived credentials and verify the caller identity and default region

## 4. Conceptual explanation

### The account as an isolation boundary

An AWS account is the hardest wall AWS provides. Resources in one account cannot directly access resources in another account unless you explicitly grant cross-account permissions. This makes accounts the right tool for separating production from development, isolating security tooling, and limiting the blast radius of a compromise or a runaway script.

When you open an AWS account, AWS creates one identity with unlimited power: the **root user**. The root user has access to every service and every billing action, and cannot be restricted by IAM policies. This makes it both the most powerful identity and the most dangerous one to use day-to-day.

### Root user protection

The root user is identified by the email address used to open the account. It should be used for a small list of tasks — closing the account, changing the email, subscribing to a support plan, and a few others — and nothing else. For everything else, you create IAM identities with least-privilege policies.

The first action after opening an account: enable Multi-Factor Authentication (MFA) on the root user. Without MFA, anyone with the root email and password has unlimited control of the account and its entire bill.

### Free plan vs Paid plan

AWS changed its free-tier model in July 2025. The current structure:

- **Free plan**: up to 6 months of credits (up to USD 200), some services restricted, credit usage visible in the Billing console. Credits do not roll over and expire at 6 months or when exhausted.
- **Paid plan**: no credits, pay for all usage, access to all services and support plans.
- **Always Free services**: a subset of services that remain free forever regardless of plan — including small amounts of Lambda invocations, DynamoDB storage, S3 requests, CloudWatch metrics, and others. Check the current Always Free list; it changes.

As of September 2026, AWS is rolling out a new project-based sign-up that adds per-project spend limits which pause resources when the limit is hit. If your account was created under this model, you may see project spend limits instead of or alongside AWS Budgets.

### AWS Budgets

AWS Budgets lets you define a cost or usage threshold and receive alerts when you approach or exceed it. Key points:

- Budgets **alert** you; they do not automatically stop spending (unless you configure a Budget Action, covered in C17-L30)
- A single cost budget with actual and forecast alerts costs nothing for accounts at typical lab scale (verify the current Budgets pricing page, as pricing can change)
- Alerts go to an SNS topic or email; email is simplest for lab use
- **Create the budget before creating any resources.** This catches surprises from day one.

### AWS CLI setup

The AWS CLI v2 authenticates using credentials. For lab use the simplest pattern is a named profile backed by an IAM user's access key (long-lived) or, better, a role you assume via `aws sso login` or `aws sts assume-role` (short-lived). CloudShell in the AWS Console is an alternative: it provides a pre-authenticated terminal tied to your console session, in the region you are viewing.

After configuring the CLI, always verify your identity and region:
```
aws sts get-caller-identity
aws configure get region
```

The first command returns your account ID, IAM user/role ARN, and user ID. If it shows the root user ARN, stop and create an IAM user or role before continuing.

### Key terms

| Term | Definition |
|---|---|
| Root user | The all-powerful identity created when an AWS account is opened, identified by the account email address |
| MFA (Multi-Factor Authentication) | A second authentication factor (TOTP app, hardware key) required in addition to the password |
| Free plan | AWS's introductory tier with up to USD 200 credits for up to 6 months |
| Always Free | Services or usage tiers that remain free regardless of plan (Lambda, DynamoDB, S3 requests, etc.) |
| AWS Budgets | A service that monitors your spend and sends alerts when thresholds are met |
| Budget Action | An IAM policy action that Budgets can apply automatically when a budget threshold is breached |
| AWS CloudShell | A browser-based shell pre-authenticated to your console session, available in most regions |
| Named profile | A set of AWS credentials stored in `~/.aws/credentials` and `~/.aws/config` for use by the CLI |
| `aws sts get-caller-identity` | A CLI command that returns the account, ARN, and user ID of the calling identity |
| Project spend limit | A per-project cap available under the new AWS sign-up flow that pauses resources when exceeded |
| Alternate contacts | Billing, Operations, and Security email addresses on the account that AWS uses for notifications |

## 5. Architecture and working principles

```mermaid
%% C17-D01 — Brewbase AWS journey from one instance to multi-AZ
graph TD
    subgraph "C17 Learning Journey"
        A["L01: Account &amp; spend controls"] --> B["L02-L05: IAM &amp; identity"]
        B --> C["L06-L10: Multi-AZ VPC"]
        C --> D["L11-L15: EC2, EBS, S3, Backup"]
        D --> E["L16-L20: ALB, Auto Scaling, RDS"]
        E --> F["L21-L24: ECS Fargate, Lambda, EKS"]
        F --> G["L25-L29: CloudWatch, CloudTrail, SSM, Security"]
        G --> H["L30-L32: Cost control &amp; capstone"]
    end

    subgraph "Brewbase Architecture Evolution"
        I["Single EC2 instance"] --> J["VPC with private subnets"]
        J --> K["ALB + Auto Scaling group"]
        K --> L["RDS Multi-AZ + Fargate"]
        L --> M["Fully HA, monitored, cost-controlled"]
    end

    H --> M
```

## 6. Real-world engineering examples

**Production account hardening**: Every AWS well-run organisation rotates root user MFA tokens annually, stores the root password in a hardware security module or sealed physical vault, and has a written process for the two or three people authorised to open the root session. The root email is an alias monitored by the security team, not a personal inbox.

**Budget alerts saving real money**: A common incident is a developer who forgets to delete a NAT gateway or an ALB. At USD 32 per month each, two forgotten gateways cost USD 64 per month. A budget alert at USD 20 actual spend would catch this in the first billing period. Teams that run without budgets often discover the problem when the finance team flags the invoice.

**CloudShell for secure CLI access**: Teams that lock down outbound internet on developer machines use CloudShell as the standard CLI environment. It is pre-authenticated, ephemeral (home directory persists between sessions but the compute does not), and runs in the same account as the console session. No local credentials are stored.

## 7. Technical demonstration

### Step 1: Protect the root user with MFA

1. Sign in to the AWS Console with your root email and password.
2. Click your account name (top right) → **Security credentials**.
3. Under **Multi-factor authentication (MFA)**, click **Assign MFA device**.
4. Choose **Authenticator app**, name it `root-mfa`, follow the prompts to scan the QR code with your TOTP app (Google Authenticator, Authy, 1Password, etc.).
5. Enter two consecutive TOTP codes to confirm, then click **Add MFA**.
6. Sign out and sign back in — AWS will now prompt for the MFA code.

After this step, **do not use the root user again** unless you need a root-only action.

### Step 2: Set alternate contacts

1. In the console, click your account name → **Account**.
2. Scroll to **Alternate contacts** and add email addresses for Billing, Operations, and Security. These should be team aliases, not personal addresses.

### Step 3: Create a USD 5 budget

```bash
# Option A: AWS Console
# Billing → Budgets → Create budget → Cost budget
# Period: Monthly, Amount: 5 USD
# Alert at 50%, 80%, 100% (actual) and 100% (forecast)
# Notification: your email address

# Option B: AWS CLI
aws budgets create-budget \
  --account-id $(aws sts get-caller-identity --query Account --output text) \
  --budget '{
    "BudgetName": "brewbase-lab-monthly",
    "BudgetLimit": {"Amount": "5", "Unit": "USD"},
    "TimeUnit": "MONTHLY",
    "BudgetType": "COST"
  }' \
  --notifications-with-subscribers '[
    {
      "Notification": {
        "NotificationType": "ACTUAL",
        "ComparisonOperator": "GREATER_THAN",
        "Threshold": 80,
        "ThresholdType": "PERCENTAGE"
      },
      "Subscribers": [{"SubscriptionType": "EMAIL", "Address": "you@example.com"}]
    },
    {
      "Notification": {
        "NotificationType": "ACTUAL",
        "ComparisonOperator": "GREATER_THAN",
        "Threshold": 100,
        "ThresholdType": "PERCENTAGE"
      },
      "Subscribers": [{"SubscriptionType": "EMAIL", "Address": "you@example.com"}]
    },
    {
      "Notification": {
        "NotificationType": "FORECASTED",
        "ComparisonOperator": "GREATER_THAN",
        "Threshold": 100,
        "ThresholdType": "PERCENTAGE"
      },
      "Subscribers": [{"SubscriptionType": "EMAIL", "Address": "you@example.com"}]
    }
  ]'
```

### Step 4: Configure the AWS CLI

```bash
# Install AWS CLI v2 if not already installed (see https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html)

# Configure a named profile
aws configure --profile brewbase-lab
# AWS Access Key ID: [your key — from IAM user, NOT root]
# AWS Secret Access Key: [your secret]
# Default region name: ap-south-1   (or your chosen region)
# Default output format: json

# Verify identity
aws sts get-caller-identity --profile brewbase-lab
# Expected: account ID, ARN showing iam::ACCOUNT_ID:user/YourName, userId

# Set the profile as default for the session
export AWS_PROFILE=brewbase-lab   # Linux/Mac
$Env:AWS_PROFILE = "brewbase-lab"  # Windows PowerShell

# Verify region
aws configure get region
# Expected: ap-south-1 (or your chosen region)
```

### Step 5: Verify the budget

```bash
aws budgets describe-budgets \
  --account-id $(aws sts get-caller-identity --query Account --output text) \
  --query 'Budgets[*].{Name:BudgetName,Limit:BudgetLimit.Amount,Type:BudgetType}'
```

## 8. Hands-on lab

See [LAB01 — Lock down the account and set a USD 5 budget](../labs/LAB01_Lock_down_the_account_and_set_a_USD_5_budget/README.md) for the full instructions.

Lab summary:
- Enable MFA on the root user and verify sign-in requires the second factor
- Create a monthly cost budget with alerts at 50%, 80%, 100% actual and 100% forecast
- Configure the AWS CLI with a non-root IAM identity and verify with `aws sts get-caller-identity`
- Confirm `aws budgets describe-budgets` returns the new budget
- Success: CLI output shows a non-root identity ARN and the budget appears in the listing

## 9. Common mistakes and troubleshooting
- **Using the root user for daily work**: The root user has no permissions boundaries. Even a typo in a CLI command can delete the entire account. Create an IAM user or role for all daily operations.
- **Skipping MFA on root**: The root email and a guessable password are the only barriers to full account takeover. MFA is not optional.
- **Setting the budget too high**: A USD 100 budget on a lab account is useless. Start at USD 5–10 for initial labs. You can raise it when you intentionally deploy more expensive resources.
- **Forgetting forecast alerts**: Actual alerts fire after spending has occurred. Forecast alerts give you advance warning before the month ends.
- **Storing long-lived root access keys**: Root access keys cannot be restricted by IAM. If you see them in `aws iam list-access-keys --user-name root`, delete them immediately.
- **Not setting alternate contacts**: AWS billing and security notifications go to the root email by default. Add team aliases so the right people receive them.

## 10. Best practices

- **Treat the root user like a break-glass credential**: Store the root MFA device and password separately, with a written access procedure involving two people.
- **Enable Free Tier usage alerts**: In the Billing console, enable the Free Tier usage alert emails under Billing preferences. These are separate from AWS Budgets.
- **Choose a region with at least three AZs**: For labs that build multi-AZ architectures, choose `ap-south-1` (Mumbai) or `us-east-1` (N. Virginia). Verify AZ count with `aws ec2 describe-availability-zones --query 'AvailabilityZones[*].ZoneName'`.
- **Tag from day one**: Establish a tagging convention before creating any resource. This course uses `Project=brewbase`, `Env=lab`, `Owner=YourName`, `Expiry=YYYY-MM-DD`. Untagged resources are the number-one cause of forgotten spend.
- **Prefer CloudShell for account setup**: For the first few lessons, CloudShell eliminates local credential setup and is always in the right region.
- **Create the budget before the first resource**: A budget created after a runaway resource has already cost money catches nothing. Create it first.

## 11. Knowledge check

1. **What is the primary security risk of using the root user for daily AWS operations?**

<details><summary>Answer</summary>
The root user cannot be restricted by IAM policies, permissions boundaries, or SCPs. Any action taken with the root user bypasses all IAM controls. A compromised root user gives an attacker unlimited access to all AWS services and billing. Even well-intentioned mistakes made as root (like a wildcard delete) have no guardrails.
</details>

2. **You run `aws sts get-caller-identity` and see `"Arn": "arn:aws:iam::123456789012:root"`. What should you do before continuing?**

<details><summary>Answer</summary>
Stop and create an IAM user or role for CLI use. The root user should not be used for CLI operations. Create an IAM user with appropriate permissions, generate access keys for that user (not root), reconfigure the CLI profile, and verify the ARN no longer shows `:root`.
</details>

3. **Your AWS Free plan account has USD 150 in credits remaining but it has been 7 months since sign-up. What happens to those credits?**

<details><summary>Answer</summary>
The credits expire. The Free plan provides credits for up to 6 months. After 6 months, the credits are forfeited regardless of remaining balance and the account is billed at Paid plan rates. Always Free services continue to be free, but anything that was drawing on credits now costs money.
</details>

4. **You set a USD 10 budget with an alert at 100% actual spend. It is the 28th of the month and your forecast shows USD 15 spend by month end, but you have only received one alert at USD 10. Why?**

<details><summary>Answer</summary>
You configured only an actual spend alert, not a forecast alert. A forecast alert would have fired earlier when the forecast crossed the threshold. Add a notification with `NotificationType: FORECASTED` and `Threshold: 100` to catch projected overruns before they become actual spend.
</details>

5. **A colleague says "just use the default VPC — it already exists and is configured for us." What is the security risk and what do you tell them?**

<details><summary>Answer</summary>
The default VPC has all subnets configured as public (auto-assign public IPs enabled) and the main route table sends all traffic to an internet gateway. Any instance launched in the default VPC gets a public IP by default and is reachable from the internet (subject to security groups). For Brewbase, this means the database tier could inadvertently be publicly addressable. Use a custom VPC with private subnets for all non-web tiers.
</details>

6. **What is the difference between an AWS Budgets alert and a Budget Action?**

<details><summary>Answer</summary>
An alert sends a notification (email or SNS) when a threshold is crossed, but takes no action. A Budget Action can apply an IAM policy, attach an SCP, or run an SSM Automation document automatically when the threshold is met — for example, applying a Deny-All policy to the lab IAM role to stop further spending. Alerts inform; Actions intervene. Budget Actions are covered in C17-L30.
</details>

7. **You are choosing between `ap-south-1` and `me-south-1` for your Brewbase lab region. What AWS-specific factor should you check before deciding?**

<details><summary>Answer</summary>
Check the number of Availability Zones in each region. Multi-AZ architectures (ALB, Auto Scaling, RDS Multi-AZ) require at least two AZs, and three AZs give better resilience. Some newer or smaller AWS regions have only two AZs. Run `aws ec2 describe-availability-zones --region me-south-1 --query 'AvailabilityZones[*].ZoneName'` to check. This course requires at least three AZs. Also check whether the services you plan to use (EKS, Fargate, etc.) are available in that region.
</details>

8. **A new AWS sign-up offers you a "project spend limit" rather than the classic budget flow. How does a project spend limit differ from an AWS Budget?**

<details><summary>Answer</summary>
A project spend limit (from AWS's new project-based sign-up rolling out since September 2026) pauses resources when the limit is hit, preventing further spend automatically. An AWS Budget only sends alerts and optionally applies a Budget Action you configure. The spend limit is more automatic but also means your resources stop running, which may affect availability. Both are useful; the choice depends on whether you want automatic pausing or controlled notification.
</details>

## 12. Practical assignment

Review and document your AWS account baseline by completing these steps in your own account:

1. Sign in as root, verify MFA is enabled, and immediately sign out.
2. Create an IAM user named `brewbase-admin` with programmatic access and `AdministratorAccess` policy (you will restrict this in C17-L02).
3. Configure an AWS CLI named profile `brewbase-lab` using the new user's access keys.
4. Run `aws sts get-caller-identity` and confirm the ARN shows the IAM user, not root.
5. Create a monthly cost budget named `brewbase-lab-monthly` at USD 10 with alerts at 80% and 100% actual and 100% forecast. Record the budget ARN.

Document: (a) the caller identity ARN, (b) the budget ARN, (c) the region you chose and why.

## 13. Lesson summary

- The AWS account is the strongest isolation boundary; the root user has unrestricted power and must be protected with MFA and used only for root-only tasks
- The Free plan provides time-limited credits; Always Free services persist; budgets and spend limits prevent surprise bills
- AWS Budgets alerts when thresholds are crossed but does not stop spending on its own — create the budget before any resource
- The AWS CLI configured with an IAM user (not root) and verified with `aws sts get-caller-identity` is the foundation for all subsequent labs
- Choose a lab region with at least three Availability Zones; set a consistent tagging convention before creating any resource

## 14. Further learning

- [AWS Account Root User Best Practices](https://docs.aws.amazon.com/IAM/latest/UserGuide/root-user-best-practices.html) — Official guidance on what the root user should and should not do
- [AWS Free Tier FAQ](https://aws.amazon.com/free/faqs/) — Current terms for the Free plan, Always Free, and credit expiry (verify at writing time)
- [AWS Budgets documentation](https://docs.aws.amazon.com/cost-management/latest/userguide/budgets-managing-costs.html) — Budget types, alert configuration, and Budget Actions
- [AWS CLI v2 Configuration Guide](https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-files.html) — Named profiles, credential provider chain, environment variables
- [AWS Well-Architected Framework — Security Pillar](https://docs.aws.amazon.com/wellarchitected/latest/security-pillar/welcome.html) — Account-level security baseline recommendations
