---
id: C17-L24
title: "Troubleshooting: container tasks that will not start"
course: C17
module: C17-M5
lesson_number: 24
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

AWS bills for what you use — but without active cost management, bills grow unexpectedly. The Brewbase team has experienced this: an engineer left a `db.r6g.xlarge` RDS instance running over a long weekend, an S3 bucket accumulated 10 TB of debug logs without a lifecycle rule, and a NAT Gateway was left in a development VPC after the resources it served were deleted.

This lesson covers AWS pricing fundamentals, the tools to monitor and forecast costs (AWS Cost Explorer, Budgets, Trusted Advisor), and practical cost optimisation strategies for Brewbase's key resources.

## 2. Prerequisites

- Completed C17-L07 (EC2 — Savings Plans and Reserved Instances apply here)
- Completed C17-L13 (S3 — lifecycle rules control storage costs)
- Completed C17-L18 (RDS — instance type and Multi-AZ drive the largest DB costs)
- Access to the AWS Billing and Cost Management console (not available to IAM users by default — requires the billing console policy)

## 3. Learning objectives

- Explain the main AWS cost dimensions: compute, storage, data transfer, and requests
- Configure an AWS Budget with an alert and a Savings Plans recommendation
- Identify unused resources and right-size over-provisioned instances with Trusted Advisor and Cost Explorer
- Apply resource tagging to enable cost allocation by team, environment, and service

## 4. Conceptual explanation

### AWS pricing dimensions

| Dimension | Examples |
|---|---|
| Compute | EC2 On-Demand, Fargate per vCPU-second, Lambda per 1ms |
| Storage | EBS per GB-month, S3 per GB-month (storage class dependent), RDS storage |
| Data transfer | Egress from AWS to internet (first 100 GB/month free, then $0.09/GB in most regions), cross-AZ ($0.01/GB each direction), cross-region |
| Requests | S3 PUT/GET ($0.0004/1,000 PUTs, $0.0004/1,000 GETs), API Gateway, DynamoDB read/write units |

**Data transfer costs are often the hidden bill driver**: an EC2 instance in ap-south-1a that makes many calls to a service in ap-south-1b pays $0.01/GB for each direction. Use VPC endpoints (Interface and Gateway) to route AWS API traffic within the VPC, avoiding both NAT Gateway fees and cross-AZ transfer for AWS service calls.

### On-Demand vs. Savings Plans vs. Reserved Instances

| Pricing model | Commitment | Discount | Flexibility |
|---|---|---|---|
| On-Demand | None | None (baseline) | Maximum |
| Savings Plans (Compute) | $/hour for 1 or 3 years | Up to 66% off On-Demand | Instance family, OS, region flexible |
| Savings Plans (EC2 Instance) | $/hour for 1 or 3 years | Up to 72% off On-Demand | Region and family fixed, AZ/size/OS flexible |
| Reserved Instances (Standard) | Instance type for 1 or 3 years | Up to 72% off On-Demand | Fixed instance type and region |
| Spot Instances | None | Up to 90% off On-Demand | Interruptible (2-min warning) |

**Savings Plans** are the modern replacement for Reserved Instances. Compute Savings Plans apply to any EC2 instance, Fargate, and Lambda — the most flexible option. Purchase 1-year Savings Plans once your production workload stabilises and you have 2+ weeks of Cost Explorer data to analyse.

### AWS Cost Explorer

Cost Explorer visualises your AWS spending over time. Key features:
- **Cost by service**: see which services are driving costs
- **Cost by tag**: see costs per environment (production vs. staging) or team
- **Rightsizing recommendations**: identifies EC2 instances where average CPU is < 40% and suggests a smaller instance type
- **Savings Plans recommendations**: based on your On-Demand usage, suggests how much to commit to in Savings Plans

### AWS Budgets

Set a budget (cost, usage, or Savings Plans) with up to 5 alert thresholds. When spend reaches a threshold (e.g., 80% of budget), AWS sends an SNS notification. Enable budget actions to automatically stop EC2 instances or switch IAM permissions when a budget is exceeded.

**Brewbase budget**: a monthly cost budget of $200 with alerts at 50%, 80%, and 100% of actual spend, plus a 100% forecast alert.

### Trusted Advisor

Trusted Advisor checks your account against AWS best practices across 5 categories: cost optimisation, performance, security, fault tolerance, and service limits. Relevant cost checks:
- **Idle EC2 instances**: CPU < 10% for 14+ days
- **Underutilised EBS volumes**: I/O < 1 IOPS/day for 7+ days (may be safe to delete or use cheaper gp3)
- **Low utilisation RDS instances**: CPU < 5% for 14+ days
- **Idle Elastic IPs**: allocated but not associated with a running instance ($3.65/month each)
- **NAT Gateway idle**: a NAT Gateway with no traffic ($32.40/month each)

### Resource tagging for cost allocation

Tags applied to AWS resources flow to the Cost and Usage Report (CUR) and Cost Explorer. The minimum recommended tags for Brewbase:

| Tag | Values | Purpose |
|---|---|---|
| `Environment` | production, staging, development | Cost by environment |
| `Team` | backend, platform, data | Cost by team |
| `Service` | orders-api, inventory-api, worker | Cost by microservice |
| `CostCenter` | (accounting code) | Finance chargeback |

Enable **Cost Allocation Tags** in the billing console to activate tags for Cost Explorer filtering. Activation takes up to 24 hours.

### Key terms

| Term | Definition |
|---|---|
| Savings Plans | A commitment to a $/hour spend in exchange for discounted compute pricing |
| Cost Explorer | AWS tool to visualise, analyse, and forecast costs |
| AWS Budgets | A service to set cost or usage alerts and automated actions |
| Trusted Advisor | Automated best-practice checks including cost optimisation |
| Cost Allocation Tags | Tags activated in the billing console to filter costs in Cost Explorer |
| Rightsizing | Choosing the smallest instance type that meets performance requirements |

## 5. Architecture and working principles

```mermaid
%% C17-D10 — reference: Brewbase HA architecture showing the resources whose costs are managed
flowchart LR
    Budget["AWS Budget\n$200/month\nAlerts at 50/80/100%"]
    CE["Cost Explorer\nRightsizing\nSavings Plans"]
    TA["Trusted Advisor\nIdle resource checks"]
    CUR["Cost and Usage\nReport (CUR)\nS3 bucket"]
    Tags["Resource Tags\nEnvironment / Team / Service"]

    Budget --> CE
    CE --> TA
    Tags --> CE
    Tags --> CUR
    CUR --> CE
```

## 6. Real-world engineering examples

**Forgotten NAT Gateway**: the Brewbase platform team deleted a development VPC's EC2 instances and RDS database but left the NAT Gateway in place. Trusted Advisor flagged it after 7 days with zero traffic bytes. The team deleted it, saving $32.40/month.

**S3 lifecycle failure**: the orders-api writes debug logs to S3. Without a lifecycle rule, the bucket accumulated 10 TB over 6 months ($230/month in Standard storage). After adding a lifecycle rule (Standard-IA after 30 days, Glacier after 90 days, delete after 365 days), the monthly cost dropped to $18/month (mostly Glacier at $0.004/GB-month).

**Savings Plans purchase**: after 3 months of stable production traffic, Cost Explorer's Savings Plans recommendation showed that committing $0.80/hour (1-year Compute Savings Plan) would save $192/month vs. On-Demand. The team purchased the plan and reduced their monthly EC2+Fargate bill by 44%.

## 7. Technical demonstration

```bash
# 1. Create a monthly cost budget with SNS alerts
aws budgets create-budget \
  --account-id $(aws sts get-caller-identity --query Account --output text --profile brewbase-lab) \
  --budget '{
    "BudgetName": "brewbase-monthly",
    "BudgetType": "COST",
    "TimeUnit": "MONTHLY",
    "BudgetLimit": {"Amount": "200", "Unit": "USD"}
  }' \
  --notifications-with-subscribers '[
    {
      "Notification": {
        "NotificationType": "ACTUAL",
        "ComparisonOperator": "GREATER_THAN",
        "Threshold": 80,
        "ThresholdType": "PERCENTAGE"
      },
      "Subscribers": [{"SubscriptionType": "EMAIL", "Address": "platform-team@brewbase.io"}]
    },
    {
      "Notification": {
        "NotificationType": "FORECASTED",
        "ComparisonOperator": "GREATER_THAN",
        "Threshold": 100,
        "ThresholdType": "PERCENTAGE"
      },
      "Subscribers": [{"SubscriptionType": "EMAIL", "Address": "platform-team@brewbase.io"}]
    }
  ]' \
  --profile brewbase-lab

# 2. List Cost Explorer rightsizing recommendations
aws ce get-rightsizing-recommendation \
  --service EC2 \
  --profile brewbase-lab

# 3. Apply required tags to key resources
EC2_IDS=$(aws ec2 describe-instances \
  --filters 'Name=tag:Name,Values=brewbase-*' 'Name=instance-state-name,Values=running' \
  --query 'Reservations[*].Instances[*].InstanceId' --output text \
  --profile brewbase-lab)

aws ec2 create-tags \
  --resources $EC2_IDS \
  --tags \
    Key=Environment,Value=production \
    Key=Team,Value=backend \
    Key=Service,Value=orders-api \
    Key=CostCenter,Value=CC-101 \
  --profile brewbase-lab
echo "Tags applied"

# 4. Check for idle Elastic IPs
aws ec2 describe-addresses \
  --query 'Addresses[?AssociationId==null].{IP:PublicIp,AllocationId:AllocationId}' \
  --output table \
  --profile brewbase-lab
# Any result here = $3.65/month per IP; release unneeded ones:
# aws ec2 release-address --allocation-id eipalloc-xxx --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB24 — Audit and tag Brewbase costs](../labs/LAB24_Audit_and_tag_Brewbase_costs/README.md) for the full instructions.

## 9. Common mistakes and troubleshooting
- **Not enabling Cost Allocation Tags**: applying tags to resources is not enough — you must activate the tags in the billing console (AWS Billing → Cost Allocation Tags → Activate). Without activation, the tags do not appear in Cost Explorer filters. Activation takes up to 24 hours.
- **Setting budgets only on actual spend (not forecast)**: a budget alert at 80% actual spend fires when you have already spent $160 out of $200. A forecasted spend alert fires when AWS projects you will exceed the budget by end of month, giving you time to act. Set both actual and forecasted alerts.
- **Ignoring cross-AZ data transfer costs**: the Brewbase monitoring team discovered that their log aggregation was generating 50 GB/day of cross-AZ traffic because the log shipper was sending logs from EC2 instances in ap-south-1a to a CloudWatch Logs VPC endpoint in ap-south-1b. Using VPC endpoints with Interface type places the endpoint in the same AZ as the caller, eliminating cross-AZ transfer for AWS API calls.
- **Purchasing Reserved Instances for unstable workloads**: a Reserved Instance is a 1–3 year commitment to an instance type in a specific region. If the workload changes (e.g., you migrate from EC2 to Fargate), the unused RI still incurs charges. Buy Savings Plans instead — they apply to any compute.

## 10. Best practices

- **Activate Cost Allocation Tags immediately**: at account creation, activate the tags you plan to use (`Environment`, `Team`, `Service`) before any resources are created. Retroactive tagging is tedious; tag at creation.
- **Review Trusted Advisor weekly**: set a weekly calendar reminder to review the cost optimisation category. Idle resources accumulate quickly in active engineering teams.
- **Use S3 Intelligent-Tiering for unpredictable access patterns**: S3 Intelligent-Tiering automatically moves objects between Standard and Standard-IA based on access patterns, with no retrieval fee and no minimum storage duration. For the Brewbase debug-log bucket (access pattern unpredictable), Intelligent-Tiering saves 20–40% vs. Standard with no management overhead.
- **Enable the Cost and Usage Report (CUR)**: the CUR exports hourly, resource-level cost data to an S3 bucket. It is the most granular cost data available. Tools like AWS QuickSight, Athena, or third-party FinOps platforms (CloudHealth, Cloudability) query the CUR to build team-level dashboards and anomaly detection.

## 11. Knowledge check

1. **What is the difference between a Compute Savings Plan and an EC2 Instance Savings Plan?**

<details><summary>Answer</summary>
A Compute Savings Plan applies to any EC2 instance (any family, region, OS, tenancy), Fargate tasks, and Lambda invocations. It is the most flexible savings plan — if you switch from `m5.large` to `c6i.xlarge` or from EC2 to Fargate, the savings plan still applies. An EC2 Instance Savings Plan applies to a specific EC2 instance family in a specific region (e.g., `m5` in `ap-south-1`), but allows any size, AZ, and OS within that family. It offers a slightly higher discount (up to 72% vs. 66%) in exchange for the reduced flexibility.
</details>

2. **What are Cost Allocation Tags, and why must you activate them in the billing console?**

<details><summary>Answer</summary>
Cost Allocation Tags are AWS resource tags that you have explicitly activated in the billing console (Billing → Cost Allocation Tags → AWS-generated and User-defined tabs). Once activated, the tag key appears as a filter dimension in Cost Explorer, allowing you to group and filter costs by team, environment, or service. Without activation, the tags exist on the resource but are not surfaced in billing reports. Activation takes up to 24 hours and must be done once per tag key per account.
</details>

3. **What AWS service identifies idle EC2 instances and underutilised EBS volumes?**

<details><summary>Answer</summary>
AWS Trusted Advisor (specifically the Cost Optimisation category) identifies: idle EC2 instances (average CPU < 10% for 14 days), underutilised EBS volumes (< 1 IOPS/day for 7 days), low-utilisation RDS instances (CPU < 5% for 14 days), unassociated Elastic IPs, and idle NAT Gateways. Trusted Advisor runs automatically and updates its findings periodically. The Business or Enterprise support plan unlocks all checks; the Free Tier exposes a subset.
</details>

4. **Why are cross-AZ data transfer costs often larger than expected?**

<details><summary>Answer</summary>
AWS charges $0.01/GB in each direction for data transferred between AZs within the same region. This charge applies not just to EC2-to-EC2 traffic but also to: EC2 to an RDS instance in a different AZ, EC2 to an Interface VPC endpoint in a different AZ, EC2 to a NAT Gateway in a different AZ, and EC2 to an ElastiCache cluster node in a different AZ. High-throughput applications (logging, monitoring, database queries) with services spread across AZs accumulate significant cross-AZ transfer costs that do not appear as a separate line item in the bill — they appear under EC2 Data Transfer Out.
</details>

5. **What is AWS Cost Explorer's rightsizing recommendation, and what metric does it use?**

<details><summary>Answer</summary>
Rightsizing recommendations identify EC2 instances where the CloudWatch average CPU utilisation over the past 14 days is below a threshold (default 40%) and suggest a smaller instance type that would still meet the peak utilisation requirement. For example, if a `m5.xlarge` averages 15% CPU with a peak of 30%, Cost Explorer might recommend `m5.large` (half the cost). The recommendation shows the monthly savings and the projected utilisation on the smaller instance. It does not consider memory utilisation (requires the CloudWatch Agent to publish memory metrics for memory-based rightsizing).
</details>

6. **How do AWS Budgets forecast alerts differ from actual spend alerts?**

<details><summary>Answer</summary>
Actual spend alerts fire when cumulative spend for the current billing period crosses the threshold (e.g., 80% of a $200 budget = $160 spent). Forecast alerts fire when AWS projects, based on current spending pace, that total spend for the month will exceed the threshold — even if current actual spend is lower. For example, if you spend $100 in the first 10 days ($10/day pace), a forecast alert at 100% fires because $10/day × 30 days = $300, which exceeds the $200 budget. Forecast alerts give you 20 days to investigate and reduce spend.
</details>

7. **What is the Cost and Usage Report (CUR), and how does it differ from Cost Explorer?**

<details><summary>Answer</summary>
The Cost and Usage Report (CUR) exports hourly, resource-level cost data (every AWS charge, every resource ARN, every tag) to an S3 bucket in gzip-compressed CSV format. It is the most granular billing data available. Cost Explorer is a managed visualisation and analysis tool that uses an aggregated, pre-processed version of the CUR. CUR is better for: resource-level analysis (which specific S3 bucket is expensive), custom FinOps dashboards (queried with Athena), team-level cost allocation, and third-party cost management tools. Cost Explorer is better for: quick daily/monthly overviews, Savings Plans recommendations, and rightsizing recommendations.
</details>

8. **What is S3 Intelligent-Tiering, and when should you use it instead of a manual lifecycle rule?**

<details><summary>Answer</summary>
S3 Intelligent-Tiering automatically moves objects between storage classes (Frequent Access, Infrequent Access, Archive Instant Access) based on actual access patterns, with no retrieval fee and no minimum storage duration in the IA tiers. It charges a small monthly monitoring fee ($0.0025/1,000 objects). Use Intelligent-Tiering when: access patterns are unpredictable (you don't know if objects will be accessed after 30 days), you want to avoid retrieval fees (Standard-IA charges per GB retrieved), or objects vary widely in size and access frequency. Use manual lifecycle rules when: access patterns are predictable (e.g., logs are never accessed after 30 days) and you want to minimise per-object monitoring costs.
</details>

## 12. Practical assignment

1. Enable Cost Allocation Tags for `Environment`, `Team`, and `Service` in the billing console
2. Create a monthly cost budget of $200 with actual (80%) and forecasted (100%) alerts
3. Apply the three required tags to all Brewbase EC2 instances, RDS instances, and S3 buckets
4. Run the Trusted Advisor cost optimisation checks and document any findings
5. Use Cost Explorer to identify the top 3 most expensive services in the last 7 days

## 13. Lesson summary

- AWS billing has four main dimensions: compute, storage, data transfer, and requests — data transfer is often the hidden driver
- Savings Plans (Compute) offer up to 66% discount in exchange for a $/hour commitment; use them for stable production workloads
- Trusted Advisor identifies idle resources; Cost Explorer identifies rightsizing opportunities and Savings Plans recommendations
- Cost Allocation Tags must be activated in the billing console to appear in Cost Explorer — apply and activate tags at account creation
- Budget forecast alerts give you time to act before you exceed the budget; actual alerts fire after the damage is done

## 14. Further learning

- [AWS Cost Management](https://docs.aws.amazon.com/cost-management/)
- [AWS Savings Plans](https://docs.aws.amazon.com/savingsplans/latest/userguide/)
- [Cost Allocation Tags](https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/cost-alloc-tags.html)
- [AWS Trusted Advisor](https://docs.aws.amazon.com/awssupport/latest/user/trusted-advisor.html)
- [Cost and Usage Report](https://docs.aws.amazon.com/cur/latest/userguide/)
