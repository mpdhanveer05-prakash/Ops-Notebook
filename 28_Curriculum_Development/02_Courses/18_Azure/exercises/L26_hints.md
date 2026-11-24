---
lesson: C18-L26
type: hints
---

# L26 Hints — Designing Brewbase on Azure for availability and recovery

**Q1 hint:** If two independent components each have 99.9% availability, what is the probability that BOTH are available at the same time? Multiply their availabilities. What does adding a third component do?

**Q2 hint:** How often is a geo-restore backup taken? What determines the RPO of an asynchronous geo-replica? Which has a lower RPO?

**Q3 hint:** When is a zone-redundant stateless deployment not sufficient for DR? Think about stateful vs. stateless workloads and regional vs. zonal failures.

**Q4 hint:** An ADR is typically a short Markdown document. What three sections are always present? The lesson's example ADR has these sections — look at their names.
