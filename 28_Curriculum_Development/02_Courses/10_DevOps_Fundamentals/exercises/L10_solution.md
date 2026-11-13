# C10-L10 Flow metrics, maturity and measurement pitfalls: reference solution

## Defects found from the definitions alone

| # | Defect | Evidence to ask for | Corrected definition |
|---|---|---|---|
| 1 | **Deployments are any `Created` or `Started` event.** Pod creation by crashes, autoscaling, node drains or configuration rollouts is counted. 38 a day is a platform activity number. | Group the raw events by reason and by owner (Deployment/ReplicaSet/Job); list the pipeline runs to production for the same week. | A deployment is a pipeline run (or promotion) that puts a new version into the production environment, one per deployment id. |
| 2 | **Lead time starts at pipeline start**, so review, merge, approval and queue time are excluded; "45 minutes" is the pipeline's run time plus rollout. | Follow five changes from first commit to production by hand and compare. | Change lead time: from the first commit of the change in version control to the production deployment, summarised by the median (and the 90th percentile). |
| 3 | **Change fail rate needs a filled `caused_by` field.** Unlinked failures vanish from the numerator, and the denominator is inflated by defect 1 (so even the linked ones are divided by far too many "deployments"). | Hotfix commits and pull requests, rollbacks and reverts, incidents beginning soon after a deployment; the count of incidents with the field empty. | Failed deployments (identified from incident links, hotfixes and rollbacks) divided by production deployments (defect 1 corrected), shown with counts. |
| 4 | **Flow efficiency is elapsed time divided by elapsed time** (with a weekday tweak), so it tends to 100 percent: 94 percent says nothing. | Time tracking or sampled "actively worked" time; the board's blocked and waiting columns. | Active (touch) time divided by flow time, where flow time runs from started to done; state whether nights and weekends count. |

Additional defects worth crediting: the weekday-only change to the denominator is a silent definition change; the dashboard does not show counts beside rates; no deduplication of rollouts across regions or environments is mentioned; and the definitions do not exclude non-production environments (a fifth defect if the event stream includes staging).

## A measurement plan (inventory team, one page)

- **Goal:** inventory changes reach customers within a few days and rarely need an urgent fix.
- **Decision metrics (four):**
  1. Change lead time: first commit to production deployment, median and 90th percentile, per week and per four weeks.
  2. Deployment frequency: production deployments per week (pipeline runs; not pod events).
  3. Change fail rate: failed deployments / production deployments, with counts; failure evidence: incident link, hotfix, rollback.
  4. Failed deployment recovery time: median of (resolved - started) for incidents caused by a deployment.
- **Sources and owners:** Git host (commit time), CI/CD event log (deployment id, environment, commit list), incident tool (cause and fix links, required fields), a weekly job that writes a CSV; the team owns the job.
- **Cadence:** the team sees the numbers first, weekly; themes for leadership quarterly, with no team-by-team ranking.
- **Guardrails:** definitions are published with each chart and changes are dated; the quarterly review of ten raw deployments and ten incident records; no individual-level metrics; metrics are not part of performance reviews or bonuses; surveys complement the numbers.
- **Experiment link:** pick one capability (for example small batches) and measure median pull-request size and lead time before and after.
- **Review date:** end of next quarter; retire any metric that did not change a decision.

## Marking notes

- At least four distinct defects with an evidence request and a corrected definition each; the four above are the expected ones.
- The plan must have no more than five metrics, pair speed with stability and include guardrails.
- Reject blame ("the inventory team is gaming it") in favour of system language ("the definition lets restarts count").
