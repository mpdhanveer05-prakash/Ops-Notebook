# C16-L03 Deployment models, regions and availability zones: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: measuring</summary>

Run `MY_LOCATION=<your city> SAMPLES=5 bash measure.sh`. If a region is `unreachable`, check your network first; if only one endpoint fails, replace its URL in `endpoints.csv`. You need six regions with numbers from two providers.
</details>

<details>
<summary>Hint 2: do the numbers make sense?</summary>

Compare each median with the physical floor in lesson section 4.7 (about 10 ms of round trip per 1,000 km). If far regions of one provider measure almost the same as near regions, you are probably measuring a nearby front door; say so in the decision and rely on the other provider's data, or on the gates, instead.
</details>

<details>
<summary>Hint 3: where to find the facts</summary>

Search for each provider's "regions and availability zones" page and its "products available by region" page. For prices open the public pricing page of one reference service per provider (for example a small VM or object storage) and select the region. Copy the unit with the number ("per hour", "per GB-month"), the date and the URL. If you cannot find it, write `unverified`.
</details>

<details>
<summary>Hint 4: the decision logic</summary>

Write it as a sequence: (1) residency: which candidates are in India? (2) services: of those, which have PostgreSQL, a container platform and object storage? (3) latency: which has the lowest trustworthy median? (4) price: how far apart are the survivors? (5) backup region: a different Indian region of the same provider so that the services match.
</details>

<details>
<summary>Hint 5: check.sh complaints</summary>

`Primary region must be ... in_india=yes`: use the region code exactly as in `measurements.csv`, on the line `Primary region: asia-south1 (Mumbai)`. `region_notes.csv has N rows with empty or TODO fields`: also look for commas inside `price_note`, which shift the columns. `decision cites a measured figure`: write numbers as `80 ms`.
</details>
