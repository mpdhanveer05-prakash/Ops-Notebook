# C10-L11 Anti-patterns and how organisations improve: reference solution

## Diagnosis of Ridgeway Bank (fictional)

| # | Anti-pattern | Evidence | Reading |
|---|---|---|---|
| 1 | Tool-first transformation | R1 (a migration mandate with no delivery target); R9 (a 25-minute pipeline inside a 63-day lead time) | Migration progress (32 of 80) is measured; delivery time is not. Even complete migration would not touch the constraint. |
| 2 | CAB-style approval theatre | R3 (three sign-offs, 11 days median, 99 percent approved); R2 (an 8-week release cycle and a 3-week freeze encourage large releases) | Approval adds delay and batch size; it rarely changes a decision, and the approvers cannot see test or monitoring evidence. |
| 3 | DevOps silo | R4 (a 12-person team makes all production deployments; 9-day median tickets); R8 (only 18 percent can release without waiting) | The wall between development and operations has been replaced by a queue for a third team. |
| 4 | Metrics as weapons | R5 (a ranking by releases; teams splitting releases) | A counted measure became a target (Goodhart's law). Splitting releases raises the count and tells nothing about value. |
| 5 | Hero culture | R6 (three people handled 80 percent of severity-1 incidents; no runbooks) | Knowledge is concentrated in people, not documented in the system; it is a risk for them and for the bank. |
| 6 (extra) | Learning without follow-through | R7 (70 percent of postmortem actions open after six months) | Reviews happen but their improvements do not enter the backlog or get capacity, so the same failures can return. |

**What the evidence explains about the 63 days.** Visible waits: 11 days of sign-off (R3) and a median 9 days of ticket time for deployment (R4) give about 20 days (they may overlap, so it is at most 20). The release cadence adds waiting that the data does not quantify: with an 8-week cycle and a 3-week freeze a finished change can wait days to weeks for the next window (R2), but the median wait is unknown. The 25-minute pipeline run is negligible. So at least 43 of the 63 days are not explained by the evidence. The constraint is probably waiting between approval, scheduling and deployment hand-offs, but this is a hypothesis: the plan must start by mapping the value stream for two applications.

## 90-day plan

Constraint: waiting between sign-off, scheduling and deployment (to be confirmed by the maps). Principle: small experiments on two applications, no new tool purchases, no reorganisation yet.

### Days 1-30: see the flow, stop the harm
- Map the value stream for two applications from ticket, approval and pipeline timestamps.
  Target: both maps published with lead time and flow efficiency computed, by day 20 (baseline: median 63 days commit to production, R9).
- Stop publishing the ranking by releases (R5); give each team its own trend of lead time and change fail rate.
  Target: the ranked report is replaced at the next monthly review (0 ranked reports).
- Start an action-tracking review for postmortem follow-ups.
  Target: the 70 percent of actions open after six months (R7) reduced to under 50 percent by day 30 by closing or cancelling stale actions with a recorded decision.

### Days 31-60: attack the waits the maps identify
- For low-risk changes in the two applications, replace the three sign-offs with peer review plus pipeline checks, with a record linked to the pull request.
  Target: median time to approval under 2 days (baseline 11 days, R3), change fail rate no worse than baseline.
- Let the two application teams deploy low-risk changes through the pipeline themselves, with the Platform Operations team reviewing the pipeline definitions rather than performing each deployment.
  Target: median ticket time for deployment under 2 days (baseline 9 days, R4).
- Pair two more engineers with the three senior engineers on every severity-1 incident and write a runbook after each.
  Target: runbooks for the two applications' top three failure modes; share of severity-1 incidents resolved by the top three engineers below 60 percent (baseline 80 percent, R6).

### Days 61-90: review, widen or stop
- Re-measure lead time, approval time, deployment ticket time and change fail rate for the pilot applications.
  Target: median commit to production for the pilots under 40 days (baseline 63 days).
- Review cadence: every two weeks, the pilot teams and an executive sponsor review the targets; each experiment is continued, widened, changed or stopped.
- Decide whether to widen to four more applications, and publish the decision with its evidence.

### Not yet
- No further platform purchases or a migration drive until the maps show which queues are the constraint.
- No reorganisation into new teams (a possible later step, C10-L05) until the experiments show where the hand-offs hurt most.

## Marking notes

- At least four anti-patterns with two or more evidence IDs each; credit the sixth (learning without follow-through) as a thoughtful extra.
- The explanation of what the evidence does and does not explain: reject a confident "the CAB causes the 63 days".
- At least three numeric targets with baselines, three phases, a review cadence and a "not yet" list.
- Blameless language: no criticism of the three senior engineers, the board members or the platform team as people.
