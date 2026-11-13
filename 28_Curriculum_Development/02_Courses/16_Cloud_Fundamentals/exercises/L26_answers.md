# C16-L26 Well-architected reviews and architecture decisions: knowledge check answers

1. **b).** Operational excellence, security, reliability, performance efficiency, cost optimisation, sustainability. (a) is a list of service categories, (c) a list of metrics and (d) lifecycle phases. Azure's framework names five pillars and handles sustainability inside its guidance; the common core is what matters.

2. **c).** An owner can act and has agreed to own the mitigation. The finder may not have authority, and the person who caused the risk should not be the only one accountable (blameless review). A department manager is usually too far away from the action unless they own the budget.

3. **Because "reliable enough" is meaningless without targets.** RTO (how long an outage may last) and RPO (how much data loss is acceptable) tell you what recovery design is required: a 24-hour RPO is met by a nightly backup, a 5-minute RPO needs replication. If nobody has written them, writing them is the first finding of the review.

4. **Example row.** id R05; pillar reliability; risk "Nightly database dump is stored on the same disk as the database and has never been restored"; impact "A disk or VM loss destroys data and backups together; an untested backup may not restore"; likelihood Medium; severity High; owner platform-engineer; mitigation "Copy dumps to object storage outside the VM, keep 30 days, run a monthly restore test". The vague version fails because it has no condition, consequence, owner or action.

5. **Protecting cost optimisation; paying with reliability.** Single zone means any VM or zone failure is a full outage. Two cheaper measures: tested off-VM backups plus a scripted rebuild so recovery fits the RTO (ADR-001 and ADR-003 in the reference), and an uptime alert so the outage is detected in minutes. Also write the triggers for revisiting (for example a second long outage or doubled volume).

6. **Status, context, decision, consequences, rejected alternatives.** The **rejected alternatives** section prevents repeated arguments: it records which options were considered and why they lost, so a proposal that repeats one needs new facts.

7. **(b) and (c).** Choosing single-zone versus two-zone is expensive to reverse and trades reliability with cost. Moving secrets trades security with speed and adds a new dependency. (a) is a routine task and (d) is trivial. An ADR is for decisions that are costly to reverse, contested, or that trade pillars.

8. **R-C, R-A, R-D, R-B.** High risks first (R-C at 1 hour before R-A at 3 days, because quick wins go first within a severity), then Medium (R-D), then Low (R-B).

9. **An ORR checks that a system can be operated; a well-architected review checks the design's qualities.** An ORR (before go-live or a major change) asks about monitoring, runbooks, on-call, tested backups, rollback rehearsals, capacity and incident communications. A well-architected review is broader and walks the pillars; an ORR can be one section of it. Depth is in C22.

10. **Any honest, hedged observation**, for example: AWS names six pillars including sustainability, Azure names five and treats sustainability inside its guidance, and Google's material leans on reference architectures and system design. You still check the current pages because frameworks are revised, pillars are renamed and questions are added, and quoting an outdated structure in a review or interview is an avoidable error.
