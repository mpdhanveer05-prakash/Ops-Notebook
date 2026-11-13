# Northgate Mutual: anti-patterns and evidence

### AP-1: Tool-first transformation
Evidence: O1 (the objective is "implement the platform", not an outcome), P-2026-11 (28 of 61 applications on the new pipeline, yet median days from commit to production rose from 41 to 51), P-2024-11.
Reading: the tool was bought and rolled out without a target such as lead time, so activity (applications migrated) rose while the outcome did not.

### AP-2: Automating a broken process
Evidence: P-2026-11 (median 84 hours waiting for manual approval and 76 hours of manual regression testing, against an 8-minute build), C2, O3.
Reading: the fast build sits between two long manual queues. Faster tooling cannot shorten waits it does not touch.

### AP-3: A separate DevOps team that becomes a gatekeeper
Evidence: O5 (only the DevOps team may change pipelines; four-week queue), O4 (developers have no production access), I10 (a change bypassed the pipeline because of a five-week queue), S8 (26 percent know whom to call about a failing stage).

### AP-4: CAB theatre
Evidence: C7 (1,312 of 1,312 approved, none rejected, 6.5 days median), C3 (developers do not attend), C8 (no field about testing or verification), S5 (17 percent understand the CAB's questions), I09 and I15 (batches of 41 and 38 changes after approval backlogs).
Reading: the CAB adds delay and batch size and no information; large batches then fail more.

### AP-5: Hero culture
Evidence: I01, I02, I04, I05, I07, I08, I10, I12, I14, I16 (engineer-A resolved 10 of 16 incidents and engineer-B 5, so 15 of 16 went to two people), I07 (paged at 02:00 because the on-call developer had no runbook).
Reading: knowledge sits in two heads; that is a risk to those people and to the company.

### AP-6: Metrics as weapons
Evidence: O8 (ranked deployments-per-team scorecard), S7 (77 percent say numbers are used to compare teams), C6 (lose deployment slots after incidents), I03 (Friday deployment to hit the month-end scorecard), I12 (review asked who approved it).

### AP-7: You build it, you run it without support
Evidence: O7 (no training, no runbook template, no reduced workload), S3 (29 percent have the runbooks and dashboards to handle incidents), I07.
