# LAB24 — Audit and tag Brewbase costs

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid (broken start)  
**Estimated cost:** Free — billing console and Cost Explorer are free; Trusted Advisor is included in Basic support. Any idle resources identified are the cleanup cost.  
**Estimated time:** ~90 minutes  

## Objective

Enable Cost Allocation Tags, create a monthly cost budget, apply the three required Brewbase resource tags to EC2/RDS/S3 resources, and audit the account for idle/unused resources using Trusted Advisor and Cost Explorer.

## Prerequisites

- AWS account with billing console access (requires the `aws-portal:ViewBilling` policy attached to the IAM user or role)
- Resources deployed in previous labs (EC2 from LAB07, RDS from LAB18 — or any existing Brewbase resources)
- Broken start: the IAM user does not have the `aws-portal:ViewBilling` permission; students must diagnose the access denied error and ask an account administrator to attach the billing policy

## Steps

### Part A: Enable Cost Allocation Tags

1. Sign in to the AWS Management Console as the account root user or a user with billing console access.
2. Navigate to **Billing and Cost Management** → **Cost Allocation Tags**.
3. Under the **User-defined cost allocation tags** tab, look for `Environment`, `Team`, and `Service`.
4. If they do not appear: open a terminal and apply a tag to any existing EC2 instance or S3 bucket, then wait up to 1 hour and refresh the page.
5. Select all three tags and click **Activate**.

**Question A1**: How long does it take for newly activated Cost Allocation Tags to appear in Cost Explorer?

**Answer A1**: Up to 24 hours.

---

### Part B: Create a monthly cost budget

1. Navigate to **AWS Budgets** → **Create budget**.
2. Select **Cost budget** and name it `brewbase-monthly`.
3. Set the budgeted amount to **$200** (or a realistic amount for your account).
4. Add two notifications:
   - Actual spend > 80%: email `your-email@example.com`
   - Forecasted spend > 100%: email `your-email@example.com`
5. Create the budget.

**Question B1**: Why set both an actual (80%) and a forecasted (100%) alert, rather than just one at 100% actual?

**Answer B1**: The 80% actual alert fires when you have already spent $160, leaving $40 of headroom. The forecasted 100% alert fires when AWS predicts you will exceed $200 by month end — it may fire in the first week of the month if the spend rate is high, giving you ~3 weeks to investigate and reduce costs before the actual alert fires.

---

### Part C: Apply tags to Brewbase resources

```bash
# List untagged EC2 instances
aws ec2 describe-instances \
  --filters 'Name=instance-state-name,Values=running' \
  --query 'Reservations[*].Instances[*].{Id:InstanceId,Name:Tags[?Key==`Name`].Value|[0],Env:Tags[?Key==`Environment`].Value|[0]}' \
  --profile brewbase-lab

# Apply required tags to all Brewbase instances
EC2_IDS=$(aws ec2 describe-instances \
  --filters 'Name=tag:Name,Values=brewbase-*' 'Name=instance-state-name,Values=running' \
  --query 'Reservations[*].Instances[*].InstanceId' --output text \
  --profile brewbase-lab)

aws ec2 create-tags \
  --resources $EC2_IDS \
  --tags Key=Environment,Value=production Key=Team,Value=backend Key=Service,Value=orders-api \
  --profile brewbase-lab

echo "Tags applied to: $EC2_IDS"
```

---

### Part D: Audit with Trusted Advisor

1. Navigate to **AWS Trusted Advisor** in the console.
2. Click **Cost Optimization**.
3. Document each finding in the table below.
4. For each idle Elastic IP found, release it:
```bash
aws ec2 describe-addresses \
  --query 'Addresses[?AssociationId==null].{IP:PublicIp,AllocationId:AllocationId}' \
  --profile brewbase-lab
# Release unneeded IPs
# aws ec2 release-address --allocation-id eipalloc-xxx --profile brewbase-lab
```

**Findings table**:

| Check | Resource | Estimated waste | Action taken |
|---|---|---|---|
| Idle EC2 instances | | | |
| Underutilised EBS | | | |
| Idle Elastic IPs | | | |
| Idle NAT Gateway | | | |

---

### Part E: Identify top 3 services in Cost Explorer

1. Navigate to **Cost Explorer** → open the main view.
2. Set date range: **Last 7 days**.
3. Set **Group by**: **Service**.
4. Note the top 3 services by cost and their amounts.

**Question E1**: Which service typically appears as the highest cost for a Brewbase environment with EC2, RDS, and a NAT Gateway?

**Answer E1**: EC2-Other — this catch-all category includes NAT Gateway hours + data processing, EBS-optimised instance surcharge, data transfer between AZs, and Elastic IP charges. The actual EC2 compute cost appears separately as "Amazon EC2".

## Validation

Success criteria:
- `Environment`, `Team`, and `Service` tags are activated in Cost Allocation Tags
- Budget `brewbase-monthly` appears in AWS Budgets with two alert thresholds
- All running Brewbase EC2 instances have the three required tags
- Any idle Elastic IPs are released

## Stretch goals (optional)

1. **Budget action**: add a budget action to the budget that stops specific EC2 instances when spend exceeds 100%.
2. **CUR**: enable the Cost and Usage Report to an S3 bucket. After 24 hours, download and inspect the hourly cost breakdown file.
3. **Cost Explorer by tag**: after the 24-hour tag activation delay, filter Cost Explorer by `Environment=production` and note how much of the total bill is tagged vs. untagged.
