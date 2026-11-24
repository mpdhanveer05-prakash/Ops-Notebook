# C17-L14 — CloudWatch: metrics, logs, alarms and dashboards: Knowledge Check Hints

**Q1 hint:** CloudWatch collects metrics at the hypervisor layer. What layer does memory utilization live at? Can the hypervisor read the guest OS's `/proc/meminfo`?

**Q2 hint:** A metric filter runs continuously and produces a *persistent metric* that persists over time. A Logs Insights query runs on demand and returns *results* for a specific time range. Which of these can trigger a CloudWatch alarm?

**Q3 hint:** Evaluation periods count consecutive data points, each of `period` seconds. With `period=300` and `evaluation-periods=3`, how many total seconds of breaching data are needed before the alarm fires?

**Q4 hint:** When an ASG scales in, its instances stop. What metric do they publish after they stop? How does `treat-missing-data notBreaching` interpret that silence?

**Q5 hint:** CloudWatch Logs has two billing dimensions: ingest ($0.57/GB) and storage ($0.03/GB/month). With no retention policy, the storage bill grows each month. What is the maximum retention period CloudWatch supports?

**Q6 hint:** A composite alarm aggregates other alarms. Would you configure the on-call pager on each individual alarm, or on one composite alarm combining all conditions? What happens to alarm volume if you page on each individual alarm?

**Q7 hint:** Test your metric filter pattern before deploying. Which `aws logs` subcommand lets you apply a filter pattern to existing log data to verify it matches the expected events?

**Q8 hint:** Think about CloudWatch's tiered storage: 1-minute data → 5-minute data → 1-hour data. Each tier has a different retention period. What is the finest granularity available after 16 days?
