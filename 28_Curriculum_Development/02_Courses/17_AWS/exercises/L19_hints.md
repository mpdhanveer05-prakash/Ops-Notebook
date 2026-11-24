# L19 Knowledge Check — Hints

**C17-L19 — HA and DR design patterns**

---

**Q1.** One metric counts seconds of downtime; the other counts seconds (or minutes) of data you are willing to lose. Which is which?

**Q2.** In a pilot light, most of the application is turned off. In a warm standby, it is running but at reduced capacity. How does that affect RTO?

**Q3.** Multi-AZ places the standby in a different AZ — but still within the same region. What happens if the region itself fails?

**Q4.** The health check and the DNS TTL both add time before the failover is complete. Add them together. `FailureThreshold × RequestInterval` gives the detection time.

**Q5.** Think about which components in the DR region are always running (data tier, DNS) vs. which are set to zero or need configuration after a failure (compute, Secrets Manager endpoint update).

**Q6.** The replication lag is not always at its lowest value. Under heavy writes, what happens to lag? The worst case, not the average, is what determines the RPO guarantee.

**Q7.** The key difference is at the storage layer. Aurora Global Database replicates at the storage level (< 1 second). RDS read replicas use logical/physical replication at the engine level (5–60 seconds). Which gives a better RPO?

**Q8.** Think about what happens to a person executing a runbook at 3 AM during an outage. What goes wrong? SSM Automation executes the same steps every time, without variation or fatigue.
