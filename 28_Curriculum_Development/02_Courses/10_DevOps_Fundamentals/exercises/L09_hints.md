# C10-L09 DORA metrics from raw data: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: 90th percentile, nearest rank</summary>

Collect all (deployment, commit) lead times for a service, sort them ascending, and take the value at position `ceil(0.9 * n)` (counting from 1). With n = 100 that is the 90th value. The reference calculator in `files/reference/dora.py` already builds the list of lead times; reuse its loop.
</details>

<details>
<summary>Hint 2: the three blocks</summary>

Assign each production deployment (after de-duplication) to a week with `(deployed_at - window_start).days // 7`. Weeks 0-3, 4-7 and 8-12 make three blocks. A deployment is failed if its id appears in `incidents.caused_by_deploy`. Report "failed of total" next to the percentage.
</details>

<details>
<summary>Hint 3: a hypothesis, not a fact</summary>

Good hypotheses are testable and concern the process, not a person: for example "the testing for the inventory reservation path did not cover a new case", or "batch size grew". Phrase it as "we suspect ... because ...; we will check by ...". Then pick one capability (small batches, test automation, deployment automation, monitoring and observability) and one experiment you could run in two weeks.
</details>

<details>
<summary>Hint 4: safeguards that are specific</summary>

"Be careful with metrics" is not a safeguard. Write rules someone could follow or break: "metrics are shown to the team first", "no metric appears in a performance review", "ten raw records are checked each quarter", "definitions changes are announced with a date".
</details>

<details>
<summary>Hint 5: the data-quality issue</summary>

Run `cut -d, -f1 ~/c10-lab09/data/deployments.csv | sort | uniq -d`. The ids that appear twice are the same deployment recorded twice by a CI webhook; count each once.
</details>
