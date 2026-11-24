# L24 Practical Assignment — Solution

**C17-L24 — Cost management and billing**

---

## Task 1: Enable Cost Allocation Tags

1. Sign in to the AWS Management Console.
2. Navigate to **Billing and Cost Management** → **Cost Allocation Tags**.
3. Under **User-defined cost allocation tags**, find the tags you have applied to resources (`Environment`, `Team`, `Service`). If they do not appear, apply tags to at least one resource and wait up to 24 hours.
4. Select all three tags and click **Activate**. Wait up to 24 hours for them to appear in Cost Explorer.

**Verification**: in Cost Explorer, click **Group by** and confirm the three tags appear in the dropdown.

---

## Task 2: Create a monthly cost budget

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)

aws budgets create-budget \
  --account-id $ACCOUNT_ID \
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
      "Subscribers": [{"SubscriptionType": "EMAIL", "Address": "your-email@example.com"}]
    },
    {
      "Notification": {
        "NotificationType": "ACTUAL",
        "ComparisonOperator": "GREATER_THAN",
        "Threshold": 100,
        "ThresholdType": "PERCENTAGE"
      },
      "Subscribers": [{"SubscriptionType": "EMAIL", "Address": "your-email@example.com"}]
    },
    {
      "Notification": {
        "NotificationType": "FORECASTED",
        "ComparisonOperator": "GREATER_THAN",
        "Threshold": 100,
        "ThresholdType": "PERCENTAGE"
      },
      "Subscribers": [{"SubscriptionType": "EMAIL", "Address": "your-email@example.com"}]
    }
  ]' \
  --profile brewbase-lab

echo "Budget created"
```

---

## Task 3: Apply tags to Brewbase resources

```bash
# Tag EC2 instances
EC2_IDS=$(aws ec2 describe-instances \
  --filters 'Name=tag:Name,Values=brewbase-*' 'Name=instance-state-name,Values=running' \
  --query 'Reservations[*].Instances[*].InstanceId' --output text \
  --profile brewbase-lab)

if [ -n "$EC2_IDS" ]; then
  aws ec2 create-tags \
    --resources $EC2_IDS \
    --tags \
      Key=Environment,Value=production \
      Key=Team,Value=backend \
      Key=Service,Value=orders-api \
    --profile brewbase-lab
  echo "Tagged EC2 instances: $EC2_IDS"
fi

# Tag RDS instances
RDS_IDS=$(aws rds describe-db-instances \
  --query 'DBInstances[?contains(DBInstanceIdentifier, `brewbase`)].DBInstanceArn' --output text \
  --profile brewbase-lab)

if [ -n "$RDS_IDS" ]; then
  for ARN in $RDS_IDS; do
    aws rds add-tags-to-resource \
      --resource-name $ARN \
      --tags Key=Environment,Value=production Key=Team,Value=backend Key=Service,Value=brewbase-db \
      --profile brewbase-lab
    echo "Tagged RDS: $ARN"
  done
fi

# Tag S3 buckets
for BUCKET in $(aws s3 ls --profile brewbase-lab | awk '{print $3}' | grep brewbase); do
  aws s3api put-bucket-tagging \
    --bucket $BUCKET \
    --tagging 'TagSet=[{Key=Environment,Value=production},{Key=Team,Value=backend},{Key=Service,Value=assets}]' \
    --profile brewbase-lab
  echo "Tagged S3: $BUCKET"
done
```

---

## Task 4: Review Trusted Advisor cost checks

1. Navigate to **AWS Trusted Advisor** in the console.
2. Click **Cost Optimization** in the left panel.
3. Document any findings:
   - Idle EC2 instances: (list instance IDs and estimated monthly savings)
   - Underutilised EBS volumes: (list volume IDs and sizes)
   - Low-utilisation RDS instances: (list instance IDs)
   - Idle Elastic IPs: check and release any unassociated IPs:
     ```bash
     aws ec2 describe-addresses \
       --query 'Addresses[?AssociationId==null].{IP:PublicIp,AllocationId:AllocationId}' \
       --profile brewbase-lab
     # For each listed AllocationId:
     # aws ec2 release-address --allocation-id eipalloc-xxx --profile brewbase-lab
     ```

---

## Task 5: Identify top 3 most expensive services in Cost Explorer

1. Navigate to **AWS Cost Explorer** in the console.
2. Set the date range to **Last 7 days**.
3. Set **Group by** to **Service**.
4. Note the top 3 services by cost.

**Typical Brewbase top services**: (1) EC2-Other (includes data transfer, EBS, NAT Gateway); (2) RDS; (3) VPC (NAT Gateway).

**CLI alternative** (if Cost Explorer API access is enabled):
```bash
aws ce get-cost-and-usage \
  --time-period "Start=$(date -d '7 days ago' +%Y-%m-%d),End=$(date +%Y-%m-%d)" \
  --granularity MONTHLY \
  --metrics BlendedCost \
  --group-by Type=DIMENSION,Key=SERVICE \
  --query 'ResultsByTime[0].Groups[*].{Service:Keys[0],Cost:Metrics.BlendedCost.Amount}' \
  --profile brewbase-lab | \
  python3 -c "import sys,json; data=json.load(sys.stdin); [print(f'{d[\"Cost\"]:>10.4f}  {d[\"Service\"]}') for d in sorted(data, key=lambda x: float(x['Cost']), reverse=True)[:3]]"
```

---

## Findings template

| Check | Resource | Estimated monthly waste | Action |
|---|---|---|---|
| Idle Elastic IP | eipalloc-xxx | $3.65 | Release |
| Underutilised EBS | vol-xxx (100 GB gp2) | $5 (switch to gp3) | Modify to gp3 |
| Low-utilisation RDS | brewbase-dev-pg (db.t3.medium) | $22 (delete dev DB) | Delete |
| **Total estimated savings** | | **$30.65/month** | |
