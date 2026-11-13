# C16-L24 How cloud pricing works: reference solution

Verified on 2026-11-13 with CPython 3.13.17 for the arithmetic (`estimate.py` in the lab). The real provider calculators could not be run from this environment, so the reference solution uses the invented Examplecloud prices; a learner's real numbers will differ and that is expected.

## Part 1: itemised estimates (Examplecloud, 730 hours per month)

Single VM: **61.75** per month. Two-zone: **388.20** per month. The line items are in section 5.3 of the lesson and are reproduced by:

```bash
python3 estimate.py prices_examplecloud.json design_single_vm.json --orders 150000
python3 estimate.py prices_examplecloud.json design_two_zone.json --orders 150000
```

## Part 2: cost note (model answer)

> **Brewbase cost comparison, Examplecloud prices (invented), on-demand, 730 h/month, 150,000 orders/month, dated 2026-11-13.**
>
> | Design | Monthly total | Per 1,000 orders |
> |---|---|---|
> | Single VM | 61.75 | 61.75 / 150 = 0.41 |
> | Two-zone | 388.20 | 388.20 / 150 = 2.59 |
>
> **Top three drivers of the two-zone design:** managed database with standby 175.20 (45%); application VMs 73.00 (19%); NAT gateways 68.40 (18%), of which 65.70 is the fixed hourly fee.
>
> **Hidden costs found:** NAT gateway hourly fee (65.70) and data (2.70); load balancer fixed fee (18.25); two public IPv4 addresses (7.30); snapshots (1.50); log ingestion (20.00, four times the single-VM design); cross-zone traffic (2.00).
>
> **Why the second design costs about 6.3 times more:** it buys resilience (two zones, standby database) and private networking (NAT), and most of those meters bill whether or not orders arrive. At 150,000 orders a month the fixed meters dominate; doubling orders would raise cost per month only slightly, so cost per 1,000 orders would fall.
>
> **Omitted:** taxes, support plan, data transfer between the database and backups, DNS, certificates, monitoring beyond logs, the time of the engineer.
>
> **Recommendation:** stay on one VM until an availability target requires the second zone; if it does, ask whether one NAT gateway (saving 32.85) or private endpoints are acceptable for non-production.

Ratio check: 388.20 / 61.75 = 6.29.

## Part 3: tags and budget

Required tags: `app=brewbase`, `env` (`prod`, `staging`, `dev`), `owner=<team mailbox>`, `expires=<yyyy-mm-dd>` on anything temporary. Budget: monthly, amount set to the estimate plus a margin; alert 1 at 80 percent of actual spend to the platform mailbox (owner: platform engineer on duty); alert 2 at 100 percent of forecast spend to the engineering manager. Add an anomaly alert for daily spikes.

## Marking notes

- Full marks require every acceptance criterion; the arithmetic must be reproducible from stated unit prices.
- Accept any real-calculator totals if region, date, size and assumptions are recorded; reject totals with no assumptions.
- A common loss of marks: leaving NAT data, snapshots or logs at zero without saying so.
- Do not penalise rounding differences under one percent.
