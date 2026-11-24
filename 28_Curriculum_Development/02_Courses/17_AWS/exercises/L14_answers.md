# C17-L14 — CloudWatch: metrics, logs, alarms and dashboards: Knowledge Check Answers

1. **Memory not in built-in metrics**: AWS cannot see inside the EC2 guest OS — the hypervisor only observes CPU cycles, network bytes, and EBS I/O. Memory is tracked by the kernel inside the instance. The CloudWatch Agent reads `/proc/meminfo` and publishes `mem_used_percent` to the `CWAgent` namespace.

2. **Metric filter vs Insights query**: A metric filter continuously processes incoming log events in real time and increments a CloudWatch metric on each pattern match — that metric can drive alarms. Insights is an ad-hoc query on historical data that returns results for investigation but does not create a persistent metric or trigger alarms.

3. **Alarm with period=300, evaluation-periods=3**: The alarm enters ALARM state when 3 consecutive 5-minute data points all breach the threshold (15 minutes total). Any data point within the 3 that does not breach resets the count.

4. **treat-missing-data notBreaching**: Controls alarm behavior when no data is published. `notBreaching` treats missing data as within threshold. For ASGs, instances that scale in stop publishing metrics; `notBreaching` prevents false alarms during scale-in. `breaching` would trigger the alarm every time capacity decreases.

5. **No retention policy**: Logs are retained indefinitely (never expire) at $0.03/GB/month. Without a retention policy, logs accumulate forever and billing grows unbounded. Always call `put-retention-policy` immediately after `create-log-group`.

6. **Composite alarm**: Evaluates multiple alarms with Boolean (AND/OR) logic. Use for on-call paging to consolidate multiple conditions into one notification, reducing alarm fatigue. Individual alarms still drive scaling policies. Each composite alarm costs $0.50/month.

7. **Case-sensitive pattern mismatch**: The filter `'"level":"ERROR"'` does not match `"Level":"ERROR"` because pattern matching is case-sensitive. Use `?'"level":"ERROR"' ?'"Level":"ERROR"'` (OR syntax) or verify the exact log format with `filter-log-events` before deploying.

8. **1-minute data older than 15 days**: AWS automatically aggregates it to 5-minute resolution (stored 63 days), then 1-hour (stored 15 months), then deletes permanently. Export to S3 before 15 days if you need 1-minute granularity for historical analysis.
