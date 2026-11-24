# C17-L14 — CloudWatch: metrics, logs, alarms and dashboards: Practical Assignment Solution

## Step 1: Create the log group with 90-day retention

```bash
aws logs create-log-group \
  --log-group-name /brewbase/orders-api \
  --profile brewbase-lab

aws logs put-retention-policy \
  --log-group-name /brewbase/orders-api \
  --retention-in-days 90 \
  --profile brewbase-lab

# Verify
aws logs describe-log-groups --log-group-name-prefix /brewbase \
  --query 'logGroups[0].{Name:logGroupName,Retention:retentionInDays}' \
  --profile brewbase-lab
# Expected: retentionInDays: 90
```

## Step 2: Create the error count metric filter

```bash
aws logs put-metric-filter \
  --log-group-name /brewbase/orders-api \
  --filter-name OrdersApiErrors \
  --filter-pattern '"level":"ERROR"' \
  --metric-transformations \
    metricName=ErrorCount,metricNamespace=Brewbase/Orders,metricValue=1,defaultValue=0 \
  --profile brewbase-lab

# Verify
aws logs describe-metric-filters \
  --log-group-name /brewbase/orders-api \
  --profile brewbase-lab
```

## Step 3: Create SNS topic and email subscription

```bash
TOPIC_ARN=$(aws sns create-topic --name brewbase-alerts \
  --query 'TopicArn' --output text --profile brewbase-lab)
echo "Topic: $TOPIC_ARN"

aws sns subscribe \
  --topic-arn $TOPIC_ARN \
  --protocol email \
  --notification-endpoint your-email@example.com \
  --profile brewbase-lab
# Check your email and click the confirmation link before the alarms can notify you
```

## Step 4: Create the CPU alarm

```bash
aws cloudwatch put-metric-alarm \
  --alarm-name brewbase-high-cpu \
  --alarm-description "ASG CPU > 80% for 10 minutes" \
  --metric-name CPUUtilization \
  --namespace AWS/EC2 \
  --dimensions Name=AutoScalingGroupName,Value=brewbase-app-asg \
  --statistic Average \
  --period 300 \
  --evaluation-periods 2 \
  --threshold 80 \
  --comparison-operator GreaterThanThreshold \
  --alarm-actions $TOPIC_ARN \
  --ok-actions $TOPIC_ARN \
  --treat-missing-data notBreaching \
  --profile brewbase-lab

echo "CPU alarm created"
```

## Step 5: Create the error rate alarm

```bash
aws cloudwatch put-metric-alarm \
  --alarm-name brewbase-high-error-rate \
  --alarm-description "Orders API: > 5 errors per minute for 2 consecutive minutes" \
  --metric-name ErrorCount \
  --namespace Brewbase/Orders \
  --statistic Sum \
  --period 60 \
  --evaluation-periods 2 \
  --threshold 5 \
  --comparison-operator GreaterThanThreshold \
  --alarm-actions $TOPIC_ARN \
  --treat-missing-data notBreaching \
  --profile brewbase-lab

echo "Error rate alarm created"
```

## Step 6: Create the composite alarm

```bash
aws cloudwatch put-composite-alarm \
  --alarm-name brewbase-operational-alert \
  --alarm-description "High CPU OR high error rate — page on-call" \
  --alarm-rule 'ALARM("brewbase-high-cpu") OR ALARM("brewbase-high-error-rate")' \
  --alarm-actions $TOPIC_ARN \
  --profile brewbase-lab

echo "Composite alarm created"

# View alarm states
aws cloudwatch describe-alarms \
  --alarm-names brewbase-high-cpu brewbase-high-error-rate brewbase-operational-alert \
  --query 'MetricAlarms[*].{Name:AlarmName,State:StateValue}' \
  --profile brewbase-lab
```

## Step 7: Create a CloudWatch dashboard

```bash
aws cloudwatch put-dashboard \
  --dashboard-name BrewbaseOps \
  --dashboard-body '{
    "widgets": [
      {
        "type": "metric",
        "x": 0, "y": 0, "width": 12, "height": 6,
        "properties": {
          "title": "ASG CPU Utilization",
          "metrics": [["AWS/EC2","CPUUtilization","AutoScalingGroupName","brewbase-app-asg"]],
          "period": 60,
          "stat": "Average",
          "view": "timeSeries",
          "yAxis": {"left": {"min": 0, "max": 100}}
        }
      },
      {
        "type": "metric",
        "x": 12, "y": 0, "width": 12, "height": 6,
        "properties": {
          "title": "Orders API Error Count (per minute)",
          "metrics": [["Brewbase/Orders","ErrorCount"]],
          "period": 60,
          "stat": "Sum",
          "view": "timeSeries",
          "yAxis": {"left": {"min": 0}}
        }
      }
    ]
  }' \
  --profile brewbase-lab

echo "Dashboard BrewbaseOps created"
```

## Cleanup

```bash
aws cloudwatch delete-alarms \
  --alarm-names brewbase-high-cpu brewbase-high-error-rate brewbase-operational-alert \
  --profile brewbase-lab

aws logs delete-metric-filter \
  --log-group-name /brewbase/orders-api \
  --filter-name OrdersApiErrors \
  --profile brewbase-lab

aws logs delete-log-group \
  --log-group-name /brewbase/orders-api \
  --profile brewbase-lab

aws cloudwatch delete-dashboards \
  --dashboard-names BrewbaseOps \
  --profile brewbase-lab

aws sns delete-topic --topic-arn $TOPIC_ARN --profile brewbase-lab
echo "Cleanup complete"
```
