# C10-L09 DORA metrics from raw data: reference solution

Computed with the lab's reference calculator and cross-checked with an independent SQLite calculation on the provided dataset (fictional, seed recorded in `tools/make_data.py`). Standard-library Python 3 on Windows (Git Bash) was used; the scripts target Ubuntu 24.04 but were not run there.

## Numbers

| Service | Deployments | Per week | Median lead (h) | 90th percentile lead (h) | Change fail rate | Recovery median (min) | Rework rate |
|---|---|---|---|---|---|---|---|
| orders-api | 129 | 10.0 | 28.2 | 54.0 | 8.5 percent (11 of 129) | 53 | 4.7 percent |
| inventory-api | 67 | 5.2 | 81.9 | 133.4 | 23.9 percent (16 of 67) | 298 | 17.9 percent |
| web | 26 | 2.0 | 242.2 | 373.8 | 7.7 percent (2 of 26) | 160 | 7.7 percent |

inventory-api change fail rate by block: weeks 0-3 **0 of 18 (0.0 percent)**, weeks 4-7 **6 of 19 (31.6 percent)**, weeks 8-12 **10 of 30 (33.3 percent)**.

Data-quality issue: the export contained 5 duplicate production deployment rows (same `deploy_id` twice, from a repeated webhook) and 166 staging rows. After removing them, 222 unique production deployments remain. Six commits at the end of the window were never deployed and are excluded from lead time (they should be reported as waiting).

## Model note

**inventory-api: deployments, fail rate and recovery, last 90 days**

For the team, not about the team. Compared with its own past:

- inventory-api shipped 67 times in 90 days (5.2 a week) with a median of 82 hours from commit to production (90 percent of changes under 133 hours).
- Instability changed sharply around week 4. In weeks 0-3, 0 of 18 deployments needed immediate intervention; in weeks 4-7, 6 of 19 did, and in weeks 8-12, 10 of 30 did. Median recovery for caused incidents is 298 minutes (16 incidents).
- Hypothesis (to test, not a conclusion): the inventory reservation changes introduced around week 4 are not covered by automated tests, and changes reach production without a fast signal that they broke something. We will check by reading the 6 failures from weeks 4-7 and listing which test would have caught each.
- Capability to improve first: test automation (with deployment automation, so that rollback is a normal pipeline run and recovery drops below an hour). Experiment: for the next two weeks add a regression test to every incident fix and measure how many repeat failures occur.
- How we will use these numbers: (1) the team sees them first and corrects any wrong data; (2) we read the trend over four-week blocks, not weekly; (3) no metric goes into a performance review or a ranking between teams; (4) each quarter we read ten raw deployment records and ten incident tickets against the dashboard; (5) any change to a definition is announced with its date.
- Data note: 5 duplicate deployment rows from repeated webhooks were counted once; staging deployments were excluded.

## Marking notes

- Percentiles within 5 percent: orders-api 51.3-56.7, inventory-api 126.7-140.1, web 355.1-392.5 (nearest rank, ceil(0.9 n) over 241, 126 and 56 (deployment, commit) pairs respectively).
- Block rates must match exactly, with counts.
- Reject a note that compares inventory-api with orders-api to say which team is better, that names a person, or that states the week-4 hypothesis as fact.
- Accept any reasonable capability from the catalogue if the experiment is small and measurable.
