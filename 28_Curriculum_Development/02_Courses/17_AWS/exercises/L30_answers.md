# L30 Knowledge Check — Answers

**C17-L30 — CloudWatch and observability**

---

**Q1.** Standard: 1-minute granularity, free for AWS service metrics. High-resolution: 1-second granularity via `--storage-resolution 1` in `put-metric-data`, costs the same per metric but enables 10/30-second alarm periods for faster detection.

**Q2.** EMF is a JSON schema written to stdout; CloudWatch Logs automatically extracts it as metrics — no extra API call. `put-metric-data` costs $0.01/1,000 API calls, adding up at high Lambda invocation rates. EMF is free for metric extraction; you only pay for the log storage you're already paying for.

**Q3.** A composite alarm uses a boolean expression of other alarms (`AND`/`OR`). Use when no single metric spike is actionable alone but a combination is (e.g., ALB 5xx AND RDS high connections = DB overload). Reduces alert fatigue from isolated transient spikes.

**Q4.** A segment is the top-level unit of work for one service (e.g., ECS orders-api handling one HTTP request). A subsegment is a child representing a downstream call (SQL query, SQS send, HTTP call). The full trace = all segments from all services for one request end-to-end.

**Q5.** Set `--tracing-config Mode=Active` on the function. The execution role needs `xray:PutTraceSegments` and `xray:PutTelemetryRecords`. For application-level tracing, add the X-Ray SDK and instrument the code.

**Q6.** Default: 1 req/sec + 5% of additional. At high traffic, 5% may be costly. Create a custom sampling rule with a lower rate (1% or 0.1%) for high-traffic paths. Keep 100% sampling for error/fault paths so every failure is always traced.

**Q7.** Logs Insights runs SQL-like queries across log groups with aggregations, field extraction, and time-range filtering. The raw log stream only shows lines in time order with no analysis. Logs Insights charges $0.005/GB scanned; structured JSON logging is needed for `fields` extraction.

**Q8.** Metric: `ApproximateAgeOfOldestMessage` (not message count — age indicates processing lag). Alarm: Maximum, period 60, evaluation-periods 3, threshold 300 (5 minutes), GreaterThanThreshold, SNS action.
