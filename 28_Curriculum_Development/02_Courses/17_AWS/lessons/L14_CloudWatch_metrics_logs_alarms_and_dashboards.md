---
id: C17-L14
title: "Backups as policy with AWS Backup"
course: C17
module: C17-M3
lesson_number: 14
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 105
---

## 1. Lesson introduction

Amazon CloudWatch is AWS's unified observability service: metrics collection, log aggregation, alerting, and dashboards in a single service. Every AWS service emits metrics to CloudWatch automatically. For Brewbase, CloudWatch monitors EC2 CPU and memory, ALB request counts and latency, RDS connections and query time, Lambda error rates, and application logs from the orders-api and worker containers.

This lesson covers CloudWatch metrics, the CloudWatch Agent for custom and OS-level metrics, log groups and metric filters, alarms with SNS notifications, and composite alarms.

## 2. Prerequisites

- Completed C17-L11 (EC2 and ASG — which emit CloudWatch metrics)
- Completed C17-L04 (SNS for alarm notifications)

## 3. Learning objectives

- Distinguish between built-in AWS metrics and custom metrics published by the CloudWatch Agent
- Create a CloudWatch alarm on EC2 CPU with SNS notification and auto-scaling action
- Create a log group and metric filter to count application errors
- Build a CloudWatch dashboard for Brewbase's key operational metrics

## 4. Conceptual explanation

### Metrics architecture

A metric is identified by a **namespace**, **metric name**, and **dimensions**. For example:
- `AWS/EC2` → `CPUUtilization` → `{InstanceId: i-xxxx}`
- `Brewbase/Orders` → `OrdersProcessed` → `{Environment: prod}`

**Resolution**: standard (1-minute granularity, free) or high-resolution (1-second, $0.30/metric/month). Built-in AWS metrics are standard. Custom metrics can be high-resolution.

**Retention**: 1-second → 3 hours; 1-minute → 15 days; 5-minute → 63 days; 1-hour → 15 months. Data older than 15 months is deleted automatically.

### CloudWatch Agent

The built-in EC2 metrics (CPU, network, disk I/O) do not include memory utilization or disk space because AWS does not have visibility into the guest OS. The CloudWatch Agent runs inside the instance and publishes these additional metrics:
- `mem_used_percent` (under `CWAgent` namespace)
- `disk_used_percent` per filesystem
- Custom application metrics from `/var/log/app.log`

The agent reads configuration from SSM Parameter Store (`/cloudwatch/agent/config`), making it easy to deploy uniformly via AWS Systems Manager.

### Log groups and metric filters

CloudWatch Logs organizes logs into **log groups** (one per application or service) and **log streams** (one per instance or container). Logs are retained based on the log group's retention setting (default: never expire, $0.03/GB/month).

A **metric filter** scans incoming log events for a pattern and increments a custom metric each time the pattern matches. Brewbase uses a metric filter to count `ERROR` lines in the orders-api log group and trigger an alarm when the error rate exceeds 5 per minute.

### Alarms

A CloudWatch alarm monitors a metric and transitions between OK, ALARM, and INSUFFICIENT_DATA states:
- **ALARM**: metric crossed the threshold for the evaluation period
- **OK**: metric is within the threshold
- **INSUFFICIENT_DATA**: not enough data points to evaluate (e.g., instance just started)

Alarm actions can trigger: SNS notification, ASG scaling policy, EC2 recovery, Lambda, or Systems Manager Automation.

**Composite alarms**: combine multiple alarms with AND/OR logic. Brewbase uses: `ALARM(HighCPU) OR ALARM(HighErrorRate)` → page on-call.

### Key terms

| Term | Definition |
|---|---|
| Metric | A time-ordered set of data points with a namespace, name, and dimensions |
| Dimension | A name-value pair that identifies a unique metric (e.g., `InstanceId: i-xxxx`) |
| Namespace | A logical grouping for metrics (e.g., `AWS/EC2`, `CWAgent`, `Brewbase/Orders`) |
| Metric filter | A pattern applied to log events to increment a CloudWatch metric on each match |
| Alarm | A CloudWatch construct that transitions state when a metric crosses a threshold |
| Log group | A container for log streams belonging to the same application or service |
| Composite alarm | An alarm whose state is derived from AND/OR logic over other alarms |
| CWAgent | The CloudWatch Agent; publishes OS-level and custom metrics not available via standard EC2 metrics |

## 5. Architecture and working principles

```mermaid
%% C17-D04 — Brewbase VPC topology (reference — see L06)
flowchart LR
    EC2["EC2 Instance\n(brewbase-app)"]
    CWAgent["CloudWatch Agent\n(SSM config)"]
    SNS["SNS Topic\n(brewbase-alerts)"]
    Dashboard["CloudWatch Dashboard\n(Brewbase Ops)"]
    LogGroup["Log Group\n/brewbase/orders-api"]
    MetricFilter["Metric Filter\nERROR count"]
    Alarm["Alarm\nErrorRate > 5/min"]

    EC2 -->|"built-in metrics\nCPU / network"| Dashboard
    EC2 --> CWAgent
    CWAgent -->|"mem_used_percent\ndisk_used_percent"| Dashboard
    EC2 -->|"app logs"| LogGroup
    LogGroup --> MetricFilter
    MetricFilter -->|"custom metric"| Alarm
    Alarm -->|"ALARM action"| SNS
```

## 6. Real-world engineering examples

**Memory alarm catches OOM before crash**: The Brewbase worker processes RabbitMQ messages in memory. Without the CloudWatch Agent, memory utilization is invisible to CloudWatch. After installing the agent, an alarm fires when `mem_used_percent` exceeds 85% for 3 consecutive minutes, alerting the on-call team before the OOM killer terminates the process.

**Metric filter catches silent errors**: The orders-api returns HTTP 500 for failed payment gateway calls but does not crash — EC2 health checks pass. A CloudWatch metric filter on the application log group counts `"level":"ERROR"` lines. When the count exceeds 5 per minute for 2 minutes, the composite alarm pages the on-call team, who discovers a payment gateway API key rotation broke the integration.

## 7. Technical demonstration

```bash
# Create a log group with 90-day retention
aws logs create-log-group \
  --log-group-name /brewbase/orders-api \
  --profile brewbase-lab

aws logs put-retention-policy \
  --log-group-name /brewbase/orders-api \
  --retention-in-days 90 \
  --profile brewbase-lab

# Create a metric filter: count ERROR lines from orders-api logs
aws logs put-metric-filter \
  --log-group-name /brewbase/orders-api \
  --filter-name OrdersApiErrors \
  --filter-pattern '"level":"ERROR"' \
  --metric-transformations \
    metricName=ErrorCount,metricNamespace=Brewbase/Orders,metricValue=1,defaultValue=0 \
  --profile brewbase-lab

# Create SNS topic for alerts
TOPIC_ARN=$(aws sns create-topic --name brewbase-alerts \
  --query 'TopicArn' --output text --profile brewbase-lab)

# Subscribe your email (you will receive a confirmation email)
aws sns subscribe \
  --topic-arn $TOPIC_ARN \
  --protocol email \
  --notification-endpoint your-email@example.com \
  --profile brewbase-lab

# Create an alarm on EC2 CPU > 80% for 2 consecutive 5-minute periods
aws cloudwatch put-metric-alarm \
  --alarm-name brewbase-high-cpu \
  --alarm-description "EC2 CPU > 80% for 10 minutes" \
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

# Create an alarm on the custom error count metric
aws cloudwatch put-metric-alarm \
  --alarm-name brewbase-high-error-rate \
  --alarm-description "Orders API errors > 5 per minute" \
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

# Create a composite alarm: either high CPU or high error rate → page on-call
aws cloudwatch put-composite-alarm \
  --alarm-name brewbase-operational-alert \
  --alarm-description "High CPU or high error rate" \
  --alarm-rule "ALARM(\"brewbase-high-cpu\") OR ALARM(\"brewbase-high-error-rate\")" \
  --alarm-actions $TOPIC_ARN \
  --profile brewbase-lab

# Create a dashboard
aws cloudwatch put-dashboard \
  --dashboard-name BrewbaseOps \
  --dashboard-body '{
    "widgets": [
      {
        "type": "metric",
        "properties": {
          "title": "ASG CPU Utilization",
          "metrics": [["AWS/EC2","CPUUtilization","AutoScalingGroupName","brewbase-app-asg"]],
          "period": 60,
          "stat": "Average",
          "view": "timeSeries"
        }
      },
      {
        "type": "metric",
        "properties": {
          "title": "Orders API Error Count",
          "metrics": [["Brewbase/Orders","ErrorCount"]],
          "period": 60,
          "stat": "Sum",
          "view": "timeSeries"
        }
      }
    ]
  }' \
  --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB14 — Build a Brewbase CloudWatch observability stack](../labs/LAB14_Build_a_Brewbase_CloudWatch_observability_stack/README.md) for the full instructions.

Lab summary:
- Create a log group with 90-day retention
- Create a metric filter counting ERROR lines
- Create an SNS topic and subscribe your email
- Create a CPU alarm and an error-count alarm
- Create a composite alarm combining both
- Build a CloudWatch dashboard with two widgets

## 9. Common mistakes and troubleshooting
- **Not setting log group retention**: the default is "Never Expire", meaning logs accumulate at $0.03/GB/month forever. Always set a retention policy (90 days for Brewbase operational logs, 1 year for security/audit logs).
- **Confusing period with evaluation-periods**: `period=300` means each data point spans 5 minutes; `evaluation-periods=2` means 2 consecutive data points (10 minutes total) must breach the threshold before the alarm fires. Shorter evaluation periods reduce false alarms but increase response latency.
- **Missing memory metrics on EC2**: CPU is built-in, memory is not. If you set an alarm on `mem_used_percent` without the CloudWatch Agent installed, the alarm stays in INSUFFICIENT_DATA state permanently.
- **Metric filter patterns are case-sensitive**: the pattern `'"level":"ERROR"'` matches exactly that string. If the application logs `"level":"error"` (lowercase), the filter will never match. Always verify the exact log format before writing the filter pattern.
- **Composite alarms incur extra charges**: each composite alarm evaluation costs $0.50/month. Use composite alarms to reduce alarm fatigue by rolling up multiple conditions into a single notification, not as a substitute for individual alarms used by scaling policies.

## 10. Best practices

- **Set log group retention on creation**: add a `put-retention-policy` call immediately after `create-log-group`. Without it, old logs accumulate and bill indefinitely.
- **Use `treat-missing-data notBreaching` for ASGs**: when instances scale in, they stop sending metrics. With `notBreaching`, missing data does not trigger the alarm, avoiding false alarms during scale-in.
- **Install the CloudWatch Agent on all EC2 instances via SSM**: use SSM Run Command or Systems Manager Distributor to deploy the agent uniformly. Store the agent config in Parameter Store at `/AmazonCloudWatch-linux`.
- **Use composite alarms for on-call pages**: individual alarms for scaling and individual alarms for notification are both needed, but on-call paging should come from a composite alarm (ORing multiple conditions) to reduce notification volume.
- **Name alarms with prefix + resource + metric**: `brewbase-app-asg-high-cpu` is better than `high-cpu-alarm`. Consistent naming makes it easy to programmatically filter and group alarms for each service.

## 11. Knowledge check

1. **Why can't you create a CloudWatch alarm for EC2 memory utilization using only built-in AWS metrics?**

<details><summary>Answer</summary>
AWS does not have visibility into the EC2 guest OS. The hypervisor can observe CPU cycles, network bytes, and EBS I/O, but memory consumption is tracked by the operating system kernel, which runs inside the instance. AWS cannot see inside the guest OS without an agent. The CloudWatch Agent (running inside the instance) reads `/proc/meminfo` and publishes `mem_used_percent` to the `CWAgent` namespace. Without the agent, there is no memory metric and an alarm on it stays INSUFFICIENT_DATA.
</details>

2. **What is a CloudWatch metric filter, and how does it differ from a CloudWatch log insights query?**

<details><summary>Answer</summary>
A metric filter continuously scans incoming log events in real time, matches a pattern, and increments a CloudWatch metric each time the pattern is found. The resulting metric can drive alarms. A CloudWatch Logs Insights query is an interactive ad-hoc query run on historical log data (similar to SQL); it returns results but does not create a persistent metric or trigger alarms. Use metric filters for real-time alerting; use Insights for investigation and analysis.
</details>

3. **An alarm has `period=300` and `evaluation-periods=3`. When does the alarm enter ALARM state?**

<details><summary>Answer</summary>
When the threshold is breached in 3 consecutive 5-minute data points (15 minutes total). Each data point is a 5-minute aggregate (300 seconds). After 3 consecutive data points all breach the threshold, the alarm transitions to ALARM. If any data point within the 3 is below the threshold, the count resets. This prevents transient spikes from triggering the alarm.
</details>

4. **What is `treat-missing-data` and why should you set it to `notBreaching` for ASG metrics?**

<details><summary>Answer</summary>
`treat-missing-data` controls how the alarm behaves when it has no data for a metric (e.g., the metric was not published for a period). Options: `notBreaching` (treat missing data as within threshold), `breaching` (treat as breaching threshold), `ignore` (keep current state), `missing` (move to INSUFFICIENT_DATA). For ASG metrics, when instances scale in and stop publishing metrics, `notBreaching` prevents the alarm from firing false positives as if the threshold were crossed. `breaching` would cause false alarms every time the fleet scales down.
</details>

5. **A CloudWatch log group has no retention policy set. What happens to logs after 1 year?**

<details><summary>Answer</summary>
Nothing — logs are retained indefinitely (never expire). CloudWatch Logs bills $0.03/GB/month for stored data, so without a retention policy, logs accumulate forever and billing grows unbounded. Always set a retention policy using `aws logs put-retention-policy`. Valid values range from 1 day to 10 years (3653 days). For Brewbase: operational logs = 90 days, security/audit logs = 1 year (365 days).
</details>

6. **What is a composite alarm, and when is it appropriate to use one?**

<details><summary>Answer</summary>
A composite alarm evaluates multiple alarms using Boolean logic (AND/OR) and transitions state based on the combined result. It does not evaluate metrics directly. Composite alarms are appropriate for on-call paging: rather than paging on each individual alarm (which creates alarm fatigue), create a composite alarm `ALARM(HighCPU) OR ALARM(HighErrors)` and configure the on-call SNS notification on only the composite alarm. Individual alarms still drive scaling policies independently. Each composite alarm costs $0.50/month.
</details>

7. **A metric filter pattern is `'"level":"ERROR"'`. The application logs the string `"Level":"ERROR"` (capital L). Will the metric filter match?**

<details><summary>Answer</summary>
No. CloudWatch metric filter patterns are case-sensitive by default. `'"level":"ERROR"'` does not match `"Level":"ERROR"` because the `l` in `level` differs from `L`. To match either form, use `?'"level":"ERROR"' ?'"Level":"ERROR"'` (space-separated OR patterns). Always verify the exact log format from a sample log event before writing the pattern. Use `aws logs filter-log-events --filter-pattern` to test against real log data.
</details>

8. **CloudWatch stores 1-minute resolution metrics for 15 days. What happens to 1-minute data older than 15 days?**

<details><summary>Answer</summary>
AWS automatically aggregates it to 5-minute resolution and stores it for 63 days. After 63 days, it is aggregated to 1-hour resolution and stored for 15 months. After 15 months, it is deleted permanently. This automatic roll-up means you lose fine-grained historical data over time — if you need 1-minute granularity for historical analysis beyond 15 days, export the data to S3 or CloudWatch Logs before it rolls up.
</details>

## 12. Practical assignment

1. Create the `/brewbase/orders-api` log group with 90-day retention
2. Create a metric filter counting `"level":"ERROR"` lines, publishing to `Brewbase/Orders` namespace
3. Create an SNS topic and subscribe your email (confirm the subscription)
4. Create a CPU alarm (threshold 80%, 2 consecutive 5-min periods) with SNS action
5. Create an error count alarm (threshold 5/min, 2 consecutive 1-min periods)
6. Create a composite alarm combining both
7. Create a CloudWatch dashboard with both metrics

## 13. Lesson summary

- CloudWatch collects built-in AWS metrics (CPU, network, disk I/O) automatically; memory and application metrics require the CloudWatch Agent
- Log groups organize log streams; always set a retention policy to control cost
- Metric filters transform log patterns into CloudWatch metrics that can drive alarms
- Alarms evaluate metrics against a threshold over evaluation-periods × period seconds; use `treat-missing-data notBreaching` for ASG metrics
- Composite alarms reduce alarm fatigue by aggregating individual alarms with AND/OR logic

## 14. Further learning

- [CloudWatch Metrics, Namespaces, and Dimensions](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/cloudwatch_concepts.html)
- [Installing the CloudWatch Agent](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Install-CloudWatch-Agent.html) — SSM-based deployment guide
- [Creating CloudWatch Alarms](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/AlarmThatSendsEmail.html)
- [CloudWatch Log Metric Filters](https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/MonitoringLogData.html) — Pattern syntax and transformation
- [Composite Alarms](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Create_Composite_Alarm.html)
