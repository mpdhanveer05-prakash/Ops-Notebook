# L30 Knowledge Check — Hints

**C17-L30 — CloudWatch and observability**

---

**Q1.** Standard metrics are free for AWS services and have 1-minute resolution. If you need to detect a CPU spike that lasts only 10 seconds, standard 1-minute alarms would miss it. What metric resolution and what alarm period would catch it?

**Q2.** `put-metric-data` is an API call. If your Lambda function runs 1 million times per day and each invocation calls `put-metric-data` for 3 metrics, how many API calls is that? What alternative embeds metrics in the log stream instead?

**Q3.** A CPU alarm fires briefly during a deploy but no customers notice. A composite alarm would prevent the page. What condition would make the alarm meaningful: CPU spike alone, or CPU spike AND 5xx errors together?

**Q4.** Think of an X-Ray trace as a request's journey log across all services. Each service writes its own entry. What is the entry for one service called, and what is a nested entry for a downstream call within that service called?

**Q5.** Two things are needed for X-Ray on Lambda: (1) a configuration change that tells Lambda to send traces, and (2) an IAM permission for the execution role. What are they?

**Q6.** At 10,000 requests/second, 5% sampling = 500 traces/second. Each trace costs $0.000005. After 1 hour that's 1.8 million traces ≈ $9. For a high-traffic path you understand well, would you keep 5% or reduce it? What path would you keep at 100%?

**Q7.** `aws logs filter-log-events` returns raw log lines. Logs Insights can count errors per hour and find the slowest API path. Which tool are you choosing between, and what is the cost model for Logs Insights?

**Q8.** Message count tells you the queue is backed up. Age of the oldest message tells you something different. What does age reveal that count does not?
