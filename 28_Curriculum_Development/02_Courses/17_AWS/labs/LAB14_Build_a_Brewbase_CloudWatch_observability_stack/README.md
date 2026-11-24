# LAB14 — Build a Brewbase CloudWatch observability stack

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-free  
**Estimated cost:** CloudWatch alarms: $0.10/alarm/month × 3 alarms = $0.30 for lab duration (seconds). Composite alarm: $0.50/month × seconds = < $0.01. Dashboard: $3/month × seconds = < $0.01. Log storage and metric filters: free at lab scale. Total < $0.01.  
**Estimated time:** ~60 minutes  

## Objective

Build an end-to-end CloudWatch observability stack for Brewbase: a log group with retention policy, an error-count metric filter, an SNS topic for notifications, two individual alarms, one composite alarm, and a dashboard.

## Prerequisites

- `brewbase-lab` CLI profile
- An email address to receive SNS notifications

## Steps

### Part A: Log group and metric filter

1. Create the log group with 90-day retention:
```bash
aws logs create-log-group \
  --log-group-name /brewbase/orders-api \
  --profile brewbase-lab

aws logs put-retention-policy \
  --log-group-name /brewbase/orders-api \
  --retention-in-days 90 \
  --profile brewbase-lab
```

2. Create the error-count metric filter:
```bash
aws logs put-metric-filter \
  --log-group-name /brewbase/orders-api \
  --filter-name OrdersApiErrors \
  --filter-pattern '"level":"ERROR"' \
  --metric-transformations \
    metricName=ErrorCount,metricNamespace=Brewbase/Orders,metricValue=1,defaultValue=0 \
  --profile brewbase-lab
```

3. Test the metric filter by publishing a sample log event:
```bash
# Create a log stream and put a sample ERROR event
aws logs create-log-stream \
  --log-group-name /brewbase/orders-api \
  --log-stream-name lab-test \
  --profile brewbase-lab

TIMESTAMP=$(date +%s000)
aws logs put-log-events \
  --log-group-name /brewbase/orders-api \
  --log-stream-name lab-test \
  --log-events "[{\"timestamp\": $TIMESTAMP, \"message\": \"{\\\"level\\\":\\\"ERROR\\\",\\\"msg\\\":\\\"payment gateway timeout\\\"}\"}]" \
  --profile brewbase-lab
```

### Part B: SNS topic and email subscription

4. Create the SNS topic:
```bash
TOPIC_ARN=$(aws sns create-topic --name brewbase-alerts \
  --query 'TopicArn' --output text --profile brewbase-lab)
echo "Topic ARN: $TOPIC_ARN"
```

5. Subscribe your email (replace `you@example.com`):
```bash
aws sns subscribe \
  --topic-arn $TOPIC_ARN \
  --protocol email \
  --notification-endpoint you@example.com \
  --profile brewbase-lab
```
   Check your email and click **Confirm subscription** before proceeding.

### Part C: Alarms

6. Create the CPU alarm:
```bash
aws cloudwatch put-metric-alarm \
  --alarm-name brewbase-high-cpu \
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
```

7. Create the error-count alarm:
```bash
aws cloudwatch put-metric-alarm \
  --alarm-name brewbase-high-error-rate \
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
```

8. Create the composite alarm:
```bash
aws cloudwatch put-composite-alarm \
  --alarm-name brewbase-operational-alert \
  --alarm-rule 'ALARM("brewbase-high-cpu") OR ALARM("brewbase-high-error-rate")' \
  --alarm-actions $TOPIC_ARN \
  --profile brewbase-lab
```

9. Check alarm states:
```bash
aws cloudwatch describe-alarms \
  --alarm-names brewbase-high-cpu brewbase-high-error-rate brewbase-operational-alert \
  --query 'MetricAlarms[*].{Name:AlarmName,State:StateValue}' \
  --profile brewbase-lab
# Individual alarms may be INSUFFICIENT_DATA if the ASG/metric has no data yet
```

### Part D: Dashboard

10. Create the CloudWatch dashboard:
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
          "period": 60, "stat": "Average", "view": "timeSeries"
        }
      },
      {
        "type": "metric",
        "x": 12, "y": 0, "width": 12, "height": 6,
        "properties": {
          "title": "Orders API Error Count",
          "metrics": [["Brewbase/Orders","ErrorCount"]],
          "period": 60, "stat": "Sum", "view": "timeSeries"
        }
      }
    ]
  }' \
  --profile brewbase-lab
echo "Dashboard BrewbaseOps created"
```

## Validation

Success criteria:
- Log group `/brewbase/orders-api` exists with `retentionInDays: 90`
- Metric filter `OrdersApiErrors` exists on the log group
- SNS subscription is `Confirmed` (check email)
- Three alarms exist: `brewbase-high-cpu`, `brewbase-high-error-rate`, `brewbase-operational-alert`
- Dashboard `BrewbaseOps` exists in CloudWatch console

## Cleanup

```bash
aws cloudwatch delete-alarms \
  --alarm-names brewbase-high-cpu brewbase-high-error-rate brewbase-operational-alert \
  --profile brewbase-lab

aws logs delete-log-group --log-group-name /brewbase/orders-api --profile brewbase-lab

aws cloudwatch delete-dashboards --dashboard-names BrewbaseOps --profile brewbase-lab

aws sns delete-topic --topic-arn $TOPIC_ARN --profile brewbase-lab
echo "Cleanup complete"
```

## Stretch goals (optional)

1. Install the CloudWatch Agent on the lab EC2 instance using SSM. Create an alarm on `mem_used_percent > 85%`. Run `stress --vm 1 --vm-bytes 80%` to trigger the alarm.
2. Create a CloudWatch Log Insights query that shows the 10 most common error messages from `/brewbase/orders-api` in the last hour. Save it as a named query in the console.
3. Create a CloudWatch Synthetics canary that runs every 5 minutes, makes an HTTP GET to the Brewbase ALB health check endpoint, and alarms when it fails.
