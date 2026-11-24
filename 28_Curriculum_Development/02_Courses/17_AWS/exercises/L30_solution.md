# L30 Practical Assignment — Solution

**C17-L30 — CloudWatch and observability**

---

## Task 1: CloudWatch dashboard

```bash
aws cloudwatch put-dashboard \
  --dashboard-name "Brewbase-Operations" \
  --dashboard-body '{
    "widgets": [
      {
        "type": "metric", "x": 0, "y": 0, "width": 12, "height": 6,
        "properties": {
          "title": "ALB Response Time p99",
          "metrics": [["AWS/ApplicationELB","TargetResponseTime",
            "LoadBalancer","app/brewbase-alb/xxx",{"stat":"p99","period":60}]],
          "view": "timeSeries"
        }
      },
      {
        "type": "metric", "x": 12, "y": 0, "width": 12, "height": 6,
        "properties": {
          "title": "ECS orders-api CPU and Memory",
          "metrics": [
            ["AWS/ECS","CPUUtilization","ServiceName","orders-api","ClusterName","brewbase-cluster",{"stat":"Average"}],
            ["AWS/ECS","MemoryUtilization","ServiceName","orders-api","ClusterName","brewbase-cluster",{"stat":"Average"}]
          ],
          "view": "timeSeries"
        }
      },
      {
        "type": "metric", "x": 0, "y": 6, "width": 12, "height": 6,
        "properties": {
          "title": "SQS Oldest Message Age",
          "metrics": [["AWS/SQS","ApproximateAgeOfOldestMessage",
            "QueueName","brewbase-orders",{"stat":"Maximum","period":60}]],
          "view": "timeSeries"
        }
      }
    ]
  }' \
  --profile brewbase-lab
```

---

## Task 2: Logs Insights query — top 10 slowest API paths

```bash
QUERY_ID=$(aws logs start-query \
  --log-group-name /ecs/orders-api \
  --start-time $(date -d '24 hours ago' +%s 2>/dev/null || date -v-24H +%s) \
  --end-time $(date +%s) \
  --query-string 'fields method, path, latencyMs | filter ispresent(latencyMs) | stats avg(latencyMs) as avg_ms, max(latencyMs) as max_ms, count() as requests by path | sort avg_ms desc | limit 10' \
  --query 'queryId' --output text \
  --profile brewbase-lab)

echo "Query ID: $QUERY_ID"
sleep 10
aws logs get-query-results --query-id $QUERY_ID --profile brewbase-lab
```

---

## Task 3: SQS age alarm

```bash
aws cloudwatch put-metric-alarm \
  --alarm-name brewbase-sqs-orders-age-alarm \
  --metric-name ApproximateAgeOfOldestMessage \
  --namespace AWS/SQS \
  --dimensions Name=QueueName,Value=brewbase-orders \
  --statistic Maximum \
  --period 60 \
  --evaluation-periods 3 \
  --threshold 300 \
  --comparison-operator GreaterThanThreshold \
  --treat-missing-data notBreaching \
  --alarm-actions arn:aws:sns:ap-south-1:123456789012:brewbase-alerts \
  --profile brewbase-lab
```

---

## Task 4: Composite alarm

```bash
# Create constituent alarms
aws cloudwatch put-metric-alarm \
  --alarm-name brewbase-alb-5xx-alarm \
  --metric-name HTTPCode_Target_5XX_Count \
  --namespace AWS/ApplicationELB \
  --dimensions Name=LoadBalancer,Value=app/brewbase-alb/xxx \
  --statistic Sum --period 60 --evaluation-periods 2 \
  --threshold 10 --comparison-operator GreaterThanThreshold \
  --profile brewbase-lab

aws cloudwatch put-metric-alarm \
  --alarm-name brewbase-ecs-cpu-alarm \
  --metric-name CPUUtilization \
  --namespace AWS/ECS \
  --dimensions Name=ServiceName,Value=orders-api Name=ClusterName,Value=brewbase-cluster \
  --statistic Average --period 60 --evaluation-periods 3 \
  --threshold 80 --comparison-operator GreaterThanOrEqualToThreshold \
  --profile brewbase-lab

# Create composite alarm
aws cloudwatch put-composite-alarm \
  --alarm-name brewbase-high-severity-alarm \
  --alarm-description "ALB 5xx AND ECS CPU high: likely overload" \
  --alarm-rule "ALARM(brewbase-alb-5xx-alarm) AND ALARM(brewbase-ecs-cpu-alarm)" \
  --alarm-actions arn:aws:sns:ap-south-1:123456789012:brewbase-alerts \
  --profile brewbase-lab
```

---

## Task 5: Enable X-Ray on Lambda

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
