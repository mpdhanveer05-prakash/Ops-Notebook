# C16-L25 Troubleshooting: the surprising bill: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: start with totals, not with details</summary>

Sum `BilledCost` per month (`BillingPeriodStart`). Compute the unit cost with `orders_daily.csv`. Only then look for where the extra money went. If you start with line items you will drown in 1,400 rows.
</details>

<details>
<summary>Hint 2: compare two months by usage type</summary>

Group by `UsageType` for September and for October and subtract. Sort descending. Three or four usage types will stand out. Be careful: a fixed hourly usage type such as `VM-Hours` can grow because of **new resources**, which is a different story from a growing quantity on one resource.
</details>

<details>
<summary>Hint 3: find the new resources</summary>

For each `ResourceName`, find the first date it was billed. Which resources first appear in October? Look at what they consume: hours only, or real traffic? Then look at their `Tags`.
</details>

<details>
<summary>Hint 4: the two usage-type causes</summary>

Two usage types jump on a specific date and stay high: one under Networking, one under Monitoring. For each, the amount of the cause is the **increase** over the normal level (October cost of that usage type minus September cost), not the whole October cost. Check the daily step to find the start date, and which resource it sits on.
</details>

<details>
<summary>Hint 5: write the findings file</summary>

`findings.json` needs a `causes` list with objects `{"id": ..., "amount_usd": ..., "evidence": ...}` and the ids `idle_staging`, `nat_backup_traffic`, `debug_logging`. The note needs an Impact, a Causes and a Prevention section, with at least three controls (budget, anomaly alert, tags, private endpoint, log retention, cleanup automation).
</details>

<details>
<summary>Hint 6: a nudge toward the expected savings</summary>

Savings = the three cause amounts. The bill without them is the October total minus those amounts; divide by October orders / 1,000 for the unit cost. It should land close to the August and September unit cost.
</details>
