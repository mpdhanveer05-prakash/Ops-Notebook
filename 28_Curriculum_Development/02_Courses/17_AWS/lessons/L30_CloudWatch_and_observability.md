---
id: C17-L30
title: "AWS cost visibility and control"
course: C17
module: C17-M7
lesson_number: 30
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 135
---

## 1. Lesson introduction

Observability is the ability to understand a system's internal state from its external outputs: metrics, logs, and traces. For Brewbase, observability means knowing when the orders-api response time degrades before customers complain, understanding which Lambda invocation is causing DLQ growth, and tracing a slow order through the entire request path.

Amazon CloudWatch is the central observability platform: metrics collection, log aggregation, alarms, dashboards, and anomaly detection. AWS X-Ray adds distributed tracing. Together they form the core of the Brewbase observability stack.

## 2. Prerequisites

- Completed C17-L10 (CloudWatch fundamentals — basic metric alarms)
- Completed C17-L22 (SQS and Lambda — the tracing target)

## 3. Learning objectives

- Create CloudWatch dashboards with key metrics for each Brewbase tier
- Configure structured logging and CloudWatch Logs Insights queries
- Set up alarms with composite conditions and SNS notifications
- Enable AWS X-Ray tracing on Lambda and ECS services

## 4. Conceptual explanation

### CloudWatch metrics

Every AWS service publishes metrics to CloudWatch automatically. Metric resolution:
- **Standard**: 1-minute granularity (default)
- **High-resolution**: 1-second granularity (custom metrics via `put-metric-data --storage-resolution 1`)

Important Brewbase metrics:

| Service | Key metrics | Alarm threshold |
|---|---|---|
| ALB | `TargetResponseTime`, `HTTPCode_Target_5XX_Count`, `HealthyHostCount` | p99 > 500ms, 5xx > 10/min |
| ECS | `CPUUtilization`, `MemoryUtilization` (per service) | CPU > 80%, Memory > 85% |
| RDS | `DatabaseConnections`, `FreeStorageSpace`, `ReadLatency` | Connections > 80% max, storage < 20% |
| SQS | `ApproximateAgeOfOldestMessage`, `NumberOfMessagesMoved` to DLQ | Age > 5min |
| Lambda | `Errors`, `Duration`, `ConcurrentExecutions`, `Throttles` | Errors > 1%, duration > 80% timeout |

### CloudWatch Logs Insights

Logs Insights queries structured logs from CloudWatch Log Groups. For Brewbase orders-api (JSON structured logs):

```sql
fields @timestamp, level, message, latencyMs, orderId
| filter level = "ERROR"
| sort @timestamp desc
| limit 100
```

Find the slowest endpoints:
```sql
fields @timestamp, method, path, latencyMs
| filter latencyMs > 1000
| stats avg(latencyMs) as avg_latency, max(latencyMs) as max_latency, count() as request_count by path
| sort avg_latency desc
```

### CloudWatch alarms

An alarm evaluates a metric against a threshold over a period. States: `OK`, `ALARM`, `INSUFFICIENT_DATA`. Actions on state transition: SNS notification, Auto Scaling, EC2 recovery.

**Composite alarms** combine multiple alarms with AND/OR:
```bash
# High-severity: ALB 5xx AND RDS connections high (likely DB overload)
aws cloudwatch put-composite-alarm \
  --alarm-name brewbase-db-overload-alarm \
  --alarm-rule "ALARM(alb-5xx-alarm) AND ALARM(rds-high-connections-alarm)"
```

### AWS X-Ray distributed tracing

X-Ray traces requests across service boundaries — from the ALB through ECS Fargate to RDS and SQS. Each service adds a **segment** to the trace; nested calls add **subsegments**. The X-Ray daemon (or ADOT collector) collects segments and sends them to X-Ray.

For Lambda: enable tracing in the function configuration. For ECS: add the X-Ray daemon as a sidecar container. For the application: add the X-Ray SDK (`aws-xray-sdk-node` for Node.js).

```javascript
// orders-api — instrument Express with X-Ray
const AWSXRay = require('aws-xray-sdk');
const app = express();
app.use(AWSXRay.express.openSegment('orders-api'));
// ... routes ...
app.use(AWSXRay.express.closeSegment());
```

### Key terms

| Term | Definition |
|---|---|
| Metric | A time-series numerical value published by an AWS service or application |
| Dimension | A name/value pair that identifies a subset of a metric (e.g., `ServiceName=orders-api`) |
| Namespace | A logical grouping of metrics (e.g., `AWS/ApplicationELB`, `Brewbase/OrdersAPI`) |
| Alarm | A CloudWatch construct that evaluates a metric against a threshold and changes state |
| Log group | A container for log streams from one or more sources |
| Trace | An X-Ray record of a request passing through multiple services, composed of segments |

## 5. Architecture and working principles

```mermaid
%% C17-D10 — reference: Brewbase HA architecture showing observability stack (CloudWatch, X-Ray) overlaid on the multi-tier architecture
flowchart TD
    ALB["ALB\nTargetResponseTime\nHTTPCode_5XX"]
    ECS["ECS Fargate\nCPUUtilization\nMemoryUtilization"]
    Lambda["Lambda\nErrors\nDuration\nThrottles"]
    RDS["RDS\nDatabaseConnections\nFreeStorageSpace"]
    SQS["SQS\nApproximateAgeOfOldestMessage\nDLQ depth"]
    CW["CloudWatch\nMetrics + Alarms\nLogs Insights"]
    XRay["AWS X-Ray\nDistributed traces"]
    SNS["SNS\nAlert notifications"]
    Dashboard["CloudWatch Dashboard\nBrewbase Operations"]

    ALB -->|"metrics"| CW
    ECS -->|"metrics + logs"| CW
    Lambda -->|"metrics + logs"| CW
    RDS -->|"metrics"| CW
    SQS -->|"metrics"| CW
    ECS -->|"traces (X-Ray daemon)"| XRay
    Lambda -->|"traces"| XRay
    CW -->|"ALARM state"| SNS
    CW --> Dashboard
    XRay --> Dashboard
```

## 6. Real-world engineering examples

**Catching a memory leak before OOM**: CloudWatch Container Insights publishes ECS `MemoryUtilization` per task per service. The orders-api composite alarm fires when memory > 85% for 3 consecutive data points (3 minutes). SNS sends a PagerDuty alert. The on-call engineer uses CloudWatch Logs Insights to query the orders-api log group for memory-related log lines and correlates with an X-Ray trace showing a 3s response time spike on the `/orders` endpoint. The root cause: an N+1 query loading order items without pagination.

**DLQ alert and investigation**: the SQS `NumberOfMessagesMoved` to DLQ alarm fires. The engineer runs a Logs Insights query on the Lambda log group: `filter @message like /ERROR/ | stats count() by errorType` and finds 100% of errors are `ValidationError` on `order_id` format. X-Ray shows the failing Lambda invocations are all from a single API client sending malformed UUIDs. Fix: add input validation at the ALB level using AWS WAF.

## 7. Technical demonstration

```bash
# 1. Create a CloudWatch dashboard
aws cloudwatch put-dashboard \
  --dashboard-name "Brewbase-Operations" \
  --dashboard-body '{
    "widgets": [
      {
        "type": "metric",
        "properties": {
          "title": "ALB Response Time p99",
          "metrics": [["AWS/ApplicationELB","TargetResponseTime",
            "LoadBalancer","app/brewbase-alb/xxx",{"stat":"p99"}]],
          "period": 60, "view": "timeSeries"
        }
      }
    ]
  }' \
  --profile brewbase-lab

# 2. Create an SQS age alarm
aws cloudwatch put-metric-alarm \
  --alarm-name brewbase-sqs-age-alarm \
  --metric-name ApproximateAgeOfOldestMessage \
  --namespace AWS/SQS \
  --dimensions Name=QueueName,Value=brewbase-orders \
  --statistic Maximum \
  --period 60 \
  --evaluation-periods 3 \
  --threshold 300 \
  --comparison-operator GreaterThanThreshold \
  --alarm-actions arn:aws:sns:ap-south-1:123456789012:brewbase-alerts \
  --profile brewbase-lab

# 3. Run a Logs Insights query
QUERY_ID=$(aws logs start-query \
  --log-group-name /ecs/orders-api \
  --start-time $(date -d '1 hour ago' +%s) \
  --end-time $(date +%s) \
  --query-string 'fields @timestamp, level, message | filter level = "ERROR" | sort @timestamp desc | limit 20' \
  --query 'queryId' --output text \
  --profile brewbase-lab)

sleep 5
aws logs get-query-results --query-id $QUERY_ID --profile brewbase-lab

# 4. Enable X-Ray on Lambda
aws lambda update-function-configuration \
  --function-name brewbase-order-processor \
  --tracing-config Mode=Active \
  --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB30 — Build the Brewbase observability dashboard](../labs/LAB30_CloudWatch_observability/README.md) for the full instructions.

## 9. Common mistakes and troubleshooting
- **Confusing metrics resolution with alarm period**: a standard 1-minute metric can be evaluated with a 1-minute alarm period. High-resolution (1-second) metrics need an alarm period of 10 or 30 seconds to match. Using a 1-minute period with a high-resolution metric results in aggregated data, losing the sub-minute detail.
- **Setting alarm thresholds too tight**: an alarm that fires on every brief CPU spike generates alert fatigue. Use `evaluation-periods 3` (3 consecutive data points above threshold) to require the condition to persist. Tune thresholds based on 2–4 weeks of historical data, not guesses.
- **Not using structured (JSON) logging**: if application logs are unstructured plain text, Logs Insights cannot parse fields with `fields` commands. The query falls back to regex. Enable JSON structured logging (`{ "level": "ERROR", "message": "...", "latencyMs": 342 }`) for all Brewbase services.
- **X-Ray sampling too aggressive**: by default X-Ray samples 5% of requests (1 req/sec + 5%). In a high-traffic service (10,000 req/sec), that is still 500 traces/sec. Each trace costs $0.000005 to record and $0.0000005 to retrieve. At 10K req/sec × 5% × 86400 s/day, the daily cost is 43,200 traces × $0.000005 ≈ $0.22/day. Set a custom sampling rule for high-traffic paths to reduce to 1%.

## 10. Best practices

- **Use Embedded Metric Format (EMF) for custom metrics**: instead of calling `put-metric-data` per metric (expensive at scale), Lambda functions can write metrics using EMF (a JSON schema in stdout that CloudWatch Logs automatically extracts as metrics). This is free for high-cardinality metrics at the cost of log volume.
- **Create a composite alarm for the pager**: instead of paging on-call for every individual alarm (CPU spike, brief 5xx), create a composite alarm that fires only when multiple correlated alarms are in ALARM state simultaneously. This reduces false-positive pages.
- **Enable Container Insights for ECS**: Container Insights publishes task-level CPU, memory, network, and storage metrics. Without it, you only get service-level aggregates. Enable it at the ECS cluster level: `--settings name=containerInsights,value=enabled`.
- **Set log retention on all log groups**: by default, CloudWatch Log Groups retain logs indefinitely (and charge accordingly). Set a retention policy (e.g., 30 days for application logs, 90 days for audit logs, 1 year for security logs) on every log group.

## 11. Knowledge check

1. **What is the difference between CloudWatch standard and high-resolution metrics?**

<details><summary>Answer</summary>
Standard metrics have 1-minute granularity and are stored at 1-second resolution for the first 3 hours, then aggregated to 1-minute for 15 days, 5-minute for 63 days, and 1-hour for 15 months. High-resolution custom metrics have 1-second granularity (specified via `--storage-resolution 1` in `put-metric-data`). High-resolution metrics cost $0.30/metric/month vs $0.30/metric/month for standard. High-resolution alarms can have 10-second or 30-second evaluation periods.
</details>

2. **What is Embedded Metric Format (EMF), and why is it preferred over `put-metric-data` for Lambda?**

<details><summary>Answer</summary>
EMF is a JSON schema that Lambda (and other services) can write to stdout. CloudWatch Logs automatically extracts the numeric values as CloudWatch metrics. The benefit: metrics are piggybacked on the existing log stream, so there is no extra API call per metric. `put-metric-data` incurs $0.01 per 1,000 API calls, which adds up at high invocation rates. EMF is free for the metric extraction (you pay only for log storage, which you're doing anyway). EMF also preserves the metric dimensions and namespace in the structured log line.
</details>

3. **What is a CloudWatch composite alarm, and when should you use one?**

<details><summary>Answer</summary>
A composite alarm uses a boolean expression of other alarms (`ALARM(alarm-a) AND ALARM(alarm-b)` or `OR`). Use it when a single metric spike is not actionable, but a combination of metrics is: e.g., ALB 5xx AND RDS high connections → likely database saturation. Composite alarms reduce alert fatigue by preventing pages for isolated, transient spikes. They can also implement tiered alerting: alert on a composite of multiple minor alarms before paging for a major outage.
</details>

4. **What is an X-Ray segment and subsegment?**

<details><summary>Answer</summary>
A segment is the top-level unit of work for one service processing a request (e.g., the ECS orders-api service handling one HTTP request). A segment contains timing data, metadata, and annotations. A subsegment is a child of a segment representing a downstream call: a SQL query to RDS, an SQS message send, an HTTP call to another service. Subsegments are shown as nested boxes in the X-Ray service map. The full trace is the collection of all segments from all services handling one request end-to-end.
</details>

5. **How do you enable X-Ray tracing on a Lambda function?**

<details><summary>Answer</summary>
Set the tracing configuration to `Mode=Active` (or `PassThrough`): `aws lambda update-function-configuration --function-name <name> --tracing-config Mode=Active`. `Active` traces all invocations. `PassThrough` only traces if the upstream request included a trace header. The Lambda execution role also needs `xray:PutTraceSegments` and `xray:PutTelemetryRecords`. For distributed tracing with the application code, also add the X-Ray SDK and instrument the application.
</details>

6. **What is the default X-Ray sampling rate, and why might you change it?**

<details><summary>Answer</summary>
Default: 1 request/second + 5% of additional requests. At low traffic, nearly all requests are traced. At high traffic (10,000 req/sec), 5% = 500 traces/sec which may be acceptable or costly. Create a custom sampling rule with a lower fixed rate (e.g., 1% or 0.1%) for high-traffic, predictable paths. Keep 100% sampling for error paths (use reservoir=0, rate=1.0 when `http.url` contains `/error` or `fault=true`) to ensure all errors are always traced.
</details>

7. **How does CloudWatch Logs Insights differ from a standard CloudWatch log stream view?**

<details><summary>Answer</summary>
A CloudWatch log stream view shows raw log lines in time order. Logs Insights runs SQL-like queries across one or more log groups, with aggregations, field extraction, and time-range filtering. It can answer: "how many ERROR logs per hour over the last 7 days", "which Lambda function has the highest average duration", or "what are the top 10 slowest API paths". Logs Insights queries run on demand (no pre-configuration), and you pay per GB of log data scanned ($0.005/GB).
</details>

8. **What metric and alarm would you create to alert on SQS queue depth growing too fast?**

<details><summary>Answer</summary>
Metric: `ApproximateAgeOfOldestMessage` (time the oldest message has been in the queue) rather than `ApproximateNumberOfMessagesVisible` (message count). Age is more actionable: a queue with 1,000 messages that are being processed quickly is fine; a queue with 100 messages where the oldest is 10 minutes old means processing is stuck. Create a CloudWatch alarm: metric `ApproximateAgeOfOldestMessage`, namespace `AWS/SQS`, dimension `QueueName=brewbase-orders`, statistic `Maximum`, period 60, evaluation-periods 3, threshold 300 (5 minutes), `GreaterThanThreshold`, alarm action: SNS topic.
</details>

## 12. Practical assignment

1. Create a CloudWatch dashboard with ALB response time, ECS CPU/memory, and SQS oldest message age widgets
2. Write a Logs Insights query that finds the top 10 slowest API paths in the orders-api log group over the past 24 hours
3. Create an SQS age alarm (threshold: 5 minutes, 3 evaluation periods) with SNS notification
4. Create a composite alarm that fires when both ALB 5xx > 10/min AND ECS orders-api CPU > 80%
5. Enable X-Ray `Active` tracing on the Brewbase Lambda order-processor function

## 13. Lesson summary

- CloudWatch collects metrics (1-min standard, 1-sec high-resolution), logs, and alarms; X-Ray provides distributed traces
- Logs Insights runs SQL-like queries across log groups (pay per GB scanned); structured JSON logging is required for field extraction
- Composite alarms combine multiple alarms with AND/OR to reduce alert fatigue
- X-Ray traces requests across ALB → ECS → Lambda → RDS as segments/subsegments; `Mode=Active` traces all invocations
- Use EMF for Lambda custom metrics (free, piggybacked on logs); set log retention on all log groups

## 14. Further learning

- [CloudWatch User Guide](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/)
- [CloudWatch Logs Insights query syntax](https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/CWL_QuerySyntax.html)
- [AWS X-Ray Developer Guide](https://docs.aws.amazon.com/xray/latest/devguide/)
- [CloudWatch Container Insights](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/ContainerInsights.html)
- [Embedded Metric Format](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch_Embedded_Metric_Format.html)
