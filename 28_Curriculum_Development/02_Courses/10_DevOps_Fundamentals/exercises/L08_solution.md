# C10-L08 The DevOps family - security, reliability and operations: reference solution

Status: the arithmetic below was checked with Python 3.13.17 on 2026-11-13. The demonstration programs in the lesson were run in Git Bash on Windows. The research statements (DORA, Accelerate, ITIL 4, SRE book) are from the author's knowledge and were not re-checked against the sources on this date; confirm against the current DORA reports before quoting. The data are fictional.

## Task 1: calculations

- Change failure rate: 18 ÷ 240 = **7.5%**.
- Board catch rate: 1 ÷ 18 = **5.6%** (it raised a question about one of the eighteen failures; a question is not proof that it would have prevented it).
- Failure rate by type, with the mapping assumed: migrations 7 ÷ 12 = **58%** (assuming all seven migration or data failures were among the twelve migrations); configuration 5 ÷ 38 = **13%**; code defects 4 ÷ 190 = **2.1%** (routine releases). The 2 environment failures cannot be attributed to one of the three change types from the data; if they were configuration changes, the configuration rate becomes 7 ÷ 38 = 18%.

## Task 2: the five questions for "abolish the board, deploy on merge, no emergency review"

1. **Speed:** the median wait of 4.0 days (90th percentile 6.5) disappears; the proposal is right that the board is a large share of lead time.
2. **Catches:** the board caught almost nothing (1 of 18), so removing it removes little real protection. But the proposal puts nothing in its place.
3. **Where and who:** code changes already had pull request review, which is the right place. Migrations (58% failed) and configuration changes made directly on servers (no review at all, 5 failures) have no expert or any peer review; the proposal does not address them.
4. **Batching:** deploying on merge reduces batch size, which is good for risk.
5. **Evidence:** the pipeline runs unit tests only, with no security scan or policy check, so on-merge deployment would have thin evidence and thin controls. "No review at all" for emergency fixes removes the record exactly when it is most valuable.

## Task 3: verdict: modify

Accept the removal of the weekly board for standard changes; reject "no controls".

| Path | Applies to | Approval | Pipeline enforces | Evidence recorded |
|---|---|---|---|---|
| Standard | Routine releases, flag and config changes made through Git | Peer review (not the author) | Unit and integration tests, secret and dependency scan, policy check, same artifact promoted, automatic rollback on failed health check | Author, reviewer, checks, artifact checksum, time |
| Normal | Database migrations, payment flow, anything labelled high risk | Peer review plus an expert (for migrations, a database engineer) in the pull request; no weekly board | Migration run against a production-sized copy; script bound to the approved artifact; rollback plan present | As above plus rehearsal result |
| Emergency | Restoring service in an incident | Incident commander authorises; no queue | Same pipeline where possible; any manual action logged | Review within two working days; actions entered as backlog tickets |

Also: bring all configuration changes under version control (the five failures had none), and add the security and policy gates the pipeline lacks.

## Task 4: remaining risks and measures

1. Reviewers become rubber stamps: sample reviews for depth; track defects found after merge on reviewed changes.
2. The "high risk" label is under-used: audit a random sample of changes each month; compare failures by label.
3. The emergency path is overused: report the share of changes using it; investigate if it exceeds a small agreed level.

## Task 5: three measures

Change lead time (commit to production; target a fall from days to hours for standard changes), change failure rate (revisit the policy if it rises above the 7.5% baseline for two consecutive months), failed deployment recovery time (revisit if it rises). **Safeguard against gaming:** the metrics are for the team's own learning and the trend, not for comparing teams or setting individual targets; "failure" is defined by customer impact, and a failure is never reclassified to protect the number.

## Marking notes

- 3 marks: calculations correct, method shown, assumption stated for the failure types.
- 5 marks: five questions each answered with a figure from the data.
- 4 marks: a modified policy with three paths, approvers, pipeline controls and evidence.
- 2 marks: weak points of the proposal found (migrations, configuration outside Git, thin pipeline, no emergency review).
- 2 marks: remaining risks with measures.
- 2 marks: three metrics with thresholds and an anti-gaming safeguard.
- Pass: 12 of 18. A pure "keep the board" or pure "abolish all control" answer without data caps at 9. Blaming a team or person is marked down.
