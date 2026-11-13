# C16-LAB03 Choose a home region for Brewbase from measurements

> Lesson: [C16-L03 Deployment models, regions and availability zones](../../lessons/L03_Deployment_Models_Regions_And_Availability_Zones.md) · Tier: `local` · Cost: free · About 90 minutes · Automation: partial · Status: draft

## Objective

Time HTTPS connections from your machine to published regional endpoints of two providers, record the results, add residency, service-availability and price notes from public pages, and write a region decision record that cites the data.

## Environment and cost

Bash with `curl` (Linux, macOS, WSL2 or Git Bash on Windows) and internet access. **No cloud account, no credentials, no resources created, no cost.** The endpoints are public; an unauthenticated request only receives a short error or status response, and a few requests per region are negligible traffic.

## Prerequisites

C16-L03 sections 4.5 to 4.8 read. A browser to open public pricing and region pages.

## Tools and versions

`curl` (any 7.x or 8.x), Bash, `awk`, `sort`. Written and run on Git Bash (Windows) with curl from MSYS2; not run on Ubuntu 24.04.

## What you will build

```text
~/c16-lab03/
  endpoints.csv       10 public regional endpoints (given): 5 AWS-hosted and 5 Google-hosted
  measurements.csv    written by measure.sh: median/min/max connect time per region
  region_notes.csv    you fill: residency, services, price note, date, source
  decision.md         your region decision record
```

## Steps

1. **Create the folder.**

   ```bash
   bash setup.sh
   ```

   ```text
   Lab folder ready: /home/you/c16-lab03
   ```

2. **Measure.** Say where you are so the file records it.

   ```bash
   MY_LOCATION=Pune SAMPLES=5 bash measure.sh
   ```

   Each endpoint is requested 5 times with `curl -w '%{time_connect}'`; the script keeps the median (TCP connect time, about one round trip). Expected shape (your numbers will differ):

   ```text
   aws/ap-south-1 (Mumbai): median 100 ms (min 80, max 106, 5 samples)
   aws/eu-west-1 (Ireland): median 288 ms (min 234, max 302, 5 samples)
   ...
   Wrote /home/you/c16-lab03/measurements.csv
   ```

   Why the median: one slow packet or a cold DNS cache should not decide the result.

3. **Read the measurements critically.** In the authoring run (from a Windows machine, location not Pune) the AWS-hosted endpoints rose with distance (Mumbai and Hyderabad near 80 to 100 ms, Ireland and N. Virginia near 285 ms), but the Google-hosted endpoints all measured about 70 to 90 ms whether the region was Mumbai or Iowa. That shows those endpoints are served by a nearby front door, so the numbers show your distance to the nearest edge, not to the region. The lesson's physical floor (section 4.7) is how you spot this. Note in your decision which measurements you trust and why. Your results may differ.

4. **Research and fill `region_notes.csv`.** For each of the 10 rows replace every `TODO`:
   - `postgres_available`, `containers_available`, `object_storage_available`: `yes`, `no` or `unverified`, from the provider's current region and service availability page.
   - `price_note`: one reference price (for example a small VM per hour, or object storage per GB-month) copied from the provider's public pricing page or calculator, with units. **Do not copy numbers from this README or any old article.**
   - `checked_date`: today, `YYYY-MM-DD`. `source_url`: the page you used.
   Add `unverified` honestly rather than guessing.

5. **Write `decision.md`.** Keep the `Primary region:` and `Backup region:` lines, each starting with a region code from `measurements.csv` that is inside India. Explain gates first (residency, services), then latency and price. Cite at least one measured number as `NN ms`. State the deployment model (public cloud, and why not multi-cloud). List two risks and what would make you revisit.

6. **Check.**

   ```bash
   bash check.sh
   ```

   ```text
   PASS 10 regions measured with at least 5 samples
   PASS 2 providers measured
   ...
   ALL CHECKS PASSED
   ```

## Validation

`check.sh` is offline. It verifies: at least 6 regions with numeric medians from 5 or more samples; at least 2 providers; no median below 2 ms; every row of `region_notes.csv` complete (no empty or `TODO`); the primary and backup regions are different, measured and `in_india=yes`; the decision cites a figure in ms, mentions residency and the public deployment model; no `TODO` left. It cannot judge whether your prices or availability facts are right: a reviewer must.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `unreachable` for every endpoint | No internet, proxy or firewall | Test `curl -I https://example.com`; export `HTTPS_PROXY` if needed |
| Some endpoints unreachable | The endpoint changed or is blocked on your network | Edit `endpoints.csv`; you need at least 6 reachable regions from 2 providers |
| `FAIL ... median(s) below 2 ms` | A local proxy or loopback answered | Disable the proxy for the test, or note it and use another network |
| `region_notes.csv has N row(s) with empty or TODO fields` | A field is still `TODO` or a comma inside `price_note` broke the columns | Fill every field; avoid commas inside fields (write `INR 4 per hour` not `INR 4, per hour`) |
| `Primary region must be ... in_india=yes` | You named a non-Indian region or a typo | Use a `region` value exactly as in `measurements.csv` |

## Cleanup

```bash
bash cleanup.sh
```

Removes the `c16-lab03` folder. Nothing was created in any cloud account.

## Stretch goals

- Add an Azure row (look up a public regional endpoint yourself) and compare.
- Run `traceroute` to two endpoints and explain where the delay appears.
- Repeat the measurements at three times of day and report the range.
- Add a data-transfer cost estimate for 500 GB per month between regions.
