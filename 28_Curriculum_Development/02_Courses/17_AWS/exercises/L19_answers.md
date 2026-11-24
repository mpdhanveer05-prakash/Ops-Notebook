# L19 Knowledge Check — Answers

**C17-L19 — HA and DR design patterns**

---

**Q1. What is the difference between RTO and RPO?**

RTO (Recovery Time Objective) is the maximum acceptable time for a system to be unavailable after a failure — it measures downtime. RPO (Recovery Point Objective) is the maximum acceptable amount of data loss, expressed as a time window — it measures how much data can be lost. A system with RTO=1hr means it can be offline for up to 1 hour. A system with RPO=15min means it can tolerate losing up to 15 minutes of transactions.

---

**Q2. What is the difference between a pilot-light and warm-standby DR strategy?**

Pilot light: only the minimum critical components (data layer — RDS read replica, S3 CRR) run in the DR region. Compute is at zero capacity and must be provisioned during failover. RTO: 10–30 minutes. Warm standby: a reduced-capacity but fully functional version of the application runs in the DR region. It can handle some production traffic immediately on failover, then scale up. RTO: minutes. Warm standby is faster but costs more (more resources running continuously in the DR region).

---

**Q3. Why can't Multi-AZ RDS serve as a DR solution for a full AWS region failure?**

Multi-AZ places the primary and standby in different Availability Zones within the same AWS region. If the entire region fails, both the primary and standby are unavailable. For regional DR, you need a cross-region solution: an RDS read replica in a second region that can be promoted to standalone, or Aurora Global Database for near-zero RPO.

---

**Q4. A Route 53 health check has `RequestInterval=10` and `FailureThreshold=3`. The DNS record has TTL=60. How long does the full DNS failover take?**

Route 53 declares the endpoint unhealthy after 3 × 10-second intervals = 30 seconds of consecutive failures. After marking the primary as unhealthy, Route 53 updates the DNS answer. Clients with cached DNS responses continue sending requests to the failed primary for up to TTL=60 seconds. Total time for all clients to reach the DR region: approximately 30 (health check) + 60 (TTL drain) = 90 seconds.

---

**Q5. In the Brewbase pilot-light strategy, which components require manual intervention and which fail over automatically?**

Automatic: Route 53 DNS failover (when the primary health check fails). No action needed: S3 CRR replica (already readable), Secrets Manager replica (already accessible). Manual (via runbook): (1) Promote the RDS read replica — 1–2 minutes. (2) Update the promoted RDS endpoint in Secrets Manager. (3) Scale the DR ASG from 0 to 2 — 3–5 minutes. (4) Verify ALB health checks pass.

---

**Q6. What is the worst-case RPO of a pilot-light strategy with an RDS read replica?**

The worst-case RPO equals the maximum replication lag at the moment of the disaster. If the typical `ReplicaLag` is 5 seconds but under heavy write load it reaches 2 minutes, the worst-case RPO is 2 minutes. During a disaster, all transactions written to the primary in the last 2 minutes are not on the read replica and are lost when it is promoted.

---

**Q7. What is an Aurora Global Database, and how does it differ from an RDS cross-region read replica for DR?**

Aurora Global Database uses Aurora's storage-layer replication to replicate to up to 5 secondary regions with a typical lag of < 1 second (RPO ≈ 1 second). Failover takes < 1 minute. In contrast, an RDS cross-region read replica uses PostgreSQL replication with typical lag of 5–60 seconds and promotion taking 1–2 minutes. Aurora Global Database provides better RPO and RTO but requires Aurora, not standard RDS PostgreSQL.

---

**Q8. Why should you automate the DR runbook with Systems Manager Automation rather than relying on a manual procedure?**

Manual procedures fail during disasters because: (1) the person is under pressure, increasing error probability; (2) steps are skipped or executed out of order; (3) the person who wrote the runbook may not be available; (4) manual steps take longer. SSM Automation documents execute steps programmatically in a fixed order with built-in error handling. They can be triggered by CloudWatch alarms (fully automated) or executed manually by any engineer with SSM permissions (semi-automated).
