# Northgate Mutual: 90-day improvement plan

Constraint (from the evidence): waiting, not building. The build takes 8 minutes (P-2026-11), while approval waits (84 hours), manual regression (76 hours) and the weekly CAB cycle (6.5 days, C7) are all queues. Added up (84 hours is 3.5 days, 76 hours is 3.2 days, plus 6.5 days; these are medians and the approval and CAB figures may overlap, so the sum is only a rough upper bound) they explain at most about two weeks of the 51 days from commit to production, so the dossier does not yet show where the other five weeks go: the first 30 days must find out, by mapping the value stream, before any larger change.
Principle: small experiments on two or three applications, measured, then widened. No new tool purchases.

## Days 1-30: see the flow and stop the worst batches
- Map the value stream for two applications (claims-portal and policy-quote) from the timestamps in the pipeline and CR system.
  Target: both maps published, with lead time and flow efficiency computed, by day 15.
- Replace the CAB review for the lowest risk class of change with peer review plus the pipeline's automated checks, for those two applications only.
  Target: median submission-to-approval for these applications below 1 day (from 6.5 days, C7).
- Stop ranking teams on deployment counts (O8, S7); publish trends to each team about itself only.
  Target: scorecard slide removed at the next monthly leadership meeting (0 ranked slides).

## Days 31-60: shorten the two long queues and share knowledge
- Automate the five most repeated manual regression checks for claims-portal in its pipeline.
  Target: median hours of manual regression for claims-portal below 40 (from 76, P-2026-11).
- Pair the two most-called engineers with two other developers on every incident for 8 weeks and write a runbook per service after each one.
  Target: 4 runbooks written; survey item S3 from 29 to at least 50 percent in a re-survey.
- Let application teams propose pipeline changes by pull request to the DevOps team's repository, reviewed within 2 working days.
  Target: median pipeline-change wait below 5 working days (from 4 weeks, O5).

## Days 61-90: review, widen or stop
- Re-measure commit-to-production, approval wait, change fail rate and recovery time for the pilot applications.
  Target: median commit-to-production for pilot applications below 30 days (from 51, P-2026-11).
- Run one blameless review for the next change-caused incident and record one action with an owner and a date (I16 had none).
  Target: 100 percent of incident reviews have a dated action.
- Review cadence: a 45-minute review every two weeks with the pilot teams and one executive sponsor; widen the experiment only where the target was met, and stop it where it was not.
