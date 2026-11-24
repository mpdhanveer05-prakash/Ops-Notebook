# LAB30 — Build the Brewbase Observability Dashboard

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** CloudWatch dashboard: $3.00/month (prorated to ~$0.004 for 1hr). Logs Insights queries: $0.005/GB scanned. Total ≈ $0.01.  
**Estimated time:** ~90 minutes  
**broken_start:** false

## Objective

Create a CloudWatch dashboard for Brewbase, run Logs Insights queries on the orders-api log group, create an SQS age alarm with SNS notification, and enable X-Ray tracing on the order-processor Lambda.

## Prerequisites

- ECS cluster `brewbase-cluster` with `orders-api` service from LAB21
- Lambda `brewbase-order-processor` from LAB22
- SQS queue `brewbase-orders` from LAB22
- SNS topic `brewbase-alerts` (create if not present)
- `brewbase-lab` CLI profile

## Steps

### Part A: Create SNS topic for alerts

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)

SNS_ARN=$(aws sns create-topic \
  --name brewbase-alerts \
  --query TopicArn --output text \
  --profile brewbase-lab)

# Subscribe your email (confirm in email)
aws sns subscribe \
  --topic-arn $SNS_ARN \
  --protocol email \
  --notification-endpoint "your-email@example.com" \
  --profile brewbase-lab

echo "SNS topic: $SNS_ARN"
```

### Part B: Create CloudWatch dashboard

```bash
# Get ALB load balancer name
ALB_NAME=$(aws elbv2 describe-load-balancers \
  --query 'LoadBalancers[?contains(LoadBalancerName,`brewbase`)].LoadBalancerArn' \
  --output text --profile brewbase-lab | sed 's|arn:aws:elasticloadbalancing:[^:]*:[^:]*:loadbalancer/||')

aws cloudwatch put-dashboard \
  --dashboard-name "Brewbase-Operations" \
  --dashboard-body "{
    \"widgets\": [
      {\"type\":\"metric\",\"x\":0,\"y\":0,\"width\":12,\"height\":6,
       \"properties\":{\"title\":\"ALB Response Time p99\",
         \"metrics\":[[\"AWS/ApplicationELB\",\"TargetResponseTime\",\"LoadBalancer\",\"$ALB_NAME\",{\"stat\":\"p99\",\"period\":60}]],
         \"view\":\"timeSeries\"}},
      {\"type\":\"metric\",\"x\":12,\"y\":0,\"width\":12,\"height\":6,
       \"properties\":{\"title\":\"SQS Oldest Message Age (seconds)\",
         \"metrics\":[[\"AWS/SQS\",\"ApproximateAgeOfOldestMessage\",\"QueueName\",\"brewbase-orders\",{\"stat\":\"Maximum\",\"period\":60}]],
         \"view\":\"timeSeries\"}},
      {\"type\":\"metric\",\"x\":0,\"y\":6,\"width\":12,\"height\":6,
       \"properties\":{\"title\":\"Lambda Errors and Throttles\",
         \"metrics\":[
           [\"AWS/Lambda\",\"Errors\",\"FunctionName\",\"brewbase-order-processor\",{\"stat\":\"Sum\",\"period\":60}],
           [\"AWS/Lambda\",\"Throttles\",\"FunctionName\",\"brewbase-order-processor\",{\"stat\":\"Sum\",\"period\":60}]
         ],
         \"view\":\"timeSeries\"}}
    ]
  }" \
  --profile brewbase-lab

echo "Dashboard created: Brewbase-Operations"
```

### Part C: Logs Insights query

```bash
# Query orders-api errors from the past 1 hour
QUERY_ID=$(aws logs start-query \
  --log-group-name /ecs/orders-api \
  --start-time $(($(date +%s) - 3600)) \
  --end-time $(date +%s) \
  --query-string 'fields @timestamp, level, message | filter level = "ERROR" | sort @timestamp desc | limit 20' \
  --query 'queryId' --output text \
  --profile brewbase-lab 2>/dev/null || echo "no-errors-log-group")

if [ "$QUERY_ID" != "no-errors-log-group" ]; then
  sleep 5
  aws logs get-query-results --query-id $QUERY_ID --profile brewbase-lab
fi
```

### Part D: SQS age alarm

```bash
aws cloudwatch put-metric-alarm \
  --alarm-name brewbase-sqs-orders-age-alarm \
  --alarm-description "Orders queue: oldest message older than 5 minutes" \
  --metric-name ApproximateAgeOfOldestMessage \
  --namespace AWS/SQS \
  --dimensions Name=QueueName,Value=brewbase-orders \
  --statistic Maximum \
  --period 60 \
  --evaluation-periods 3 \
  --threshold 300 \
  --comparison-operator GreaterThanThreshold \
  --treat-missing-data notBreaching \
  --alarm-actions $SNS_ARN \
  --ok-actions $SNS_ARN \
  --profile brewbase-lab

echo "Alarm created: brewbase-sqs-orders-age-alarm"

# Check alarm state
aws cloudwatch describe-alarms \
  --alarm-names brewbase-sqs-orders-age-alarm \
  --query 'MetricAlarms[0].{State:StateValue,Reason:StateReason}' \
  --profile brewbase-lab
```

### Part E: Enable X-Ray on Lambda

```bash
aws lambda update-function-configuration \
  --function-name brewbase-order-processor \
  --tracing-config Mode=Active \
  --profile brewbase-lab

aws lambda get-function-configuration \
  --function-name brewbase-order-processor \
  --query 'TracingConfig.Mode' \
  --profile brewbase-lab
# Expected: Active
```

## Validation

Success criteria:
- `Brewbase-Operations` dashboard appears in CloudWatch console with 3 widgets
- SQS alarm `brewbase-sqs-orders-age-alarm` exists with state `OK` or `INSUFFICIENT_DATA`
- Lambda `brewbase-order-processor` has `TracingConfig.Mode = Active`

## Cleanup

```bash
aws cloudwatch delete-dashboards --dashboard-names Brewbase-Operations --profile brewbase-lab
aws cloudwatch delete-alarms --alarm-names brewbase-sqs-orders-age-alarm --profile brewbase-lab
aws lambda update-function-configuration \
  --function-name brewbase-order-processor \
  --tracing-config Mode=PassThrough \
  --profile brewbase-lab
aws sns delete-topic --topic-arn $SNS_ARN --profile brewbase-lab
echo "Cleanup complete"
```
