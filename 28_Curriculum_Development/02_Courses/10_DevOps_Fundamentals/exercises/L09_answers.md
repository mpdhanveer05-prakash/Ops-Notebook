# C10-L09 DORA metrics from raw data: knowledge check answers

1. **(c) Code coverage percentage.** Deployment frequency, change lead time, failed deployment recovery time, change fail rate and rework rate are the five. Coverage is a code-quality measure; it can be useful, but it is not part of DORA's delivery model and is easy to inflate without improving tests.

2. **Calculation.**
   - Deployment frequency: 8 deployments / 2 weeks = **4 per week**.
   - Change fail rate: 2 failed deployments / 8 = **25 percent**.
   - Failed deployment recovery time: the median of 45 and 135 is their average, **90 minutes**.
   - Rework rate: one unplanned fix deployment (the hotfix) / 8 = **12.5 percent**. The incident fixed by turning a flag off created no fix deployment, so it counts in change fail rate but not in rework rate.

3. **Faster but less stable.** Throughput improved while instability tripled (5 to 15 percent), so the pair says the team is not simply "improving"; it is moving faster and breaking more. DORA's research generally finds speed and stability rising together, so a divergence points at something specific. Next: look at when the fail rate rose (weekly blocks), whether batches got larger or testing was skipped to hit the speed, which services or kinds of change fail, how long recovery takes, and what changed in the process in that quarter. Do not conclude from percentages alone; check the counts (15 percent of 20 deployments is 3 failures).

4. **Renaming.** "Time to restore service" (MTTR) was measured over any outage, including ones with nothing to do with how the team delivers software, such as a cloud provider failure. The renamed metric, failed deployment recovery time, concerns recovery after a deployment that needed immediate intervention, so it measures the delivery process. Incidents with no deployment cause (provider outages, expired certificates, bad upstream data) are excluded from this metric. They still matter and should be tracked separately in your reliability practice. (Check dora.dev for the current wording; the exact timing of the rename was not verified for this lesson.)

5. **Goodhart's law.** Two likely distortions: teams split changes into trivial deployments (or deploy no-op changes) to raise frequency; and quality signals worsen because speed is rewarded, for example tests skipped, incidents not linked to deployments so change fail rate looks better. Other valid ones: lead time clock started at merge instead of first commit; incidents closed early. Safeguards (any three well-argued): read the metrics as a profile, never one metric alone; look at each team's own trend rather than a target or a rank; let the team own and audit the data; sample raw records quarterly; keep the metrics out of bonuses and individual reviews; write definitions down and date changes; combine with a survey. The strongest reply also offers an alternative: give leadership a view of capability themes across teams (for example "waiting for approval dominates lead time in six teams") instead of a team ranking.

6. **Median 7 hours, mean 17.2 hours.** Sorted: 4, 6, 7, 9, 60; the middle value is 7. The mean is (4+6+7+9+60)/5 = 86/5 = 17.2. Show the median (and mention the 60-hour change separately): it describes what a typical change experienced, and the outlier is information to investigate, not to average away.

7. **It hides waiting before merge.** Review time, queueing for a reviewer, and the time a branch lives before the pull request is merged all fall outside the dashboard's clock. A large gap suggests weak **working in small batches**, **trunk-based development** (long-lived branches) or **streamlined change approval / code review** practices. Fix the definition first (start at the first commit), then investigate.

8. **No, not on this evidence.** One failure in eight deployments is 12.5 percent, but a single failure moves the percentage by 12.5 points; this is a tiny sample. Show the counts (1 of 8, previously 0 of however many), look at a longer window (a quarter, or weekly blocks over 13 weeks) and look at the incident itself. If failures keep appearing over several months, then treat it as a trend.
