---
lesson: C18-L26
type: answers
---

# L26 Answers — Designing Brewbase on Azure for availability and recovery

**Q1.** How is composite availability calculated for a service that depends on three independent components, each with 99.9% availability?

Composite availability is the product of the individual availabilities: 0.999 × 0.999 × 0.999 ≈ 0.997, or 99.7%. Adding dependencies in a serial (all-required) path always reduces overall availability. This is why Brewbase designs for zone redundancy at every tier — a failure in any single component can take down the entire request path.

**Q2.** What is the difference between geo-restore and a geo-replica for PostgreSQL disaster recovery?

Geo-restore creates a new server from an automatically replicated backup in the paired region. The backup is taken periodically, so RPO is hours (up to the backup interval). RTO depends on database size. A geo-replica is a continuous asynchronous replica in another region. RPO is seconds to minutes (replication lag). RTO is the time to promote the replica, which is minutes. Geo-replicas have lower RPO and RTO but cost more.

**Q3.** When should Azure Site Recovery (ASR) be used instead of zone-redundant deployments for Brewbase VMs?

ASR is used when zone-redundant deployment is not feasible — for example, when VM images contain stateful application data or configuration that cannot be replicated by deploying new instances, when legacy workloads require a "lift-and-shift" DR approach, or when the target recovery is in a different region rather than a different zone. For stateless Brewbase VMs, zone-redundant VMSS is preferred; ASR is a fallback for stateful workloads with no cloud-native HA option.

**Q4.** What is an Architecture Decision Record (ADR) and what three elements does it contain?

An ADR is a short document that records a significant architectural decision. It contains: (1) the **context** — the forces and constraints driving the decision; (2) the **decision** — what was decided and why that option was chosen over alternatives; (3) the **consequences** — the trade-offs accepted, including both positive outcomes and known risks or limitations.
