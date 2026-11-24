---
lesson: C18-L21
type: hints
---

# L21 Hints — Azure Monitor, Log Analytics, and Application Insights

**Q1 hint:** Does a diagnostic setting require an agent on the resource? Does AMA work on PaaS services like PostgreSQL? Which collects guest OS metrics such as memory usage from a VM?

**Q2 hint:** HTTP status codes starting with "5" are server errors. In KQL, `startswith` works on strings. `bin(TimeGenerated, 1h)` rounds timestamps to hour boundaries. `render timechart` plots the result.

**Q3 hint:** How quickly can a metric alert detect a CPU spike? What is the minimum evaluation interval for a log alert? Which type requires a KQL query to be written?

**Q4 hint:** The connection string is found in the Application Insights resource overview. What is the difference between `APPLICATIONINSIGHTS_CONNECTION_STRING` and `APPINSIGHTS_INSTRUMENTATIONKEY`?
