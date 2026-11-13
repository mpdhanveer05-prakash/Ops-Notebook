# C16-L25 Troubleshooting: the surprising bill: reference solution

Verified on 2026-11-13 on Windows Git Bash with CPython 3.13.17 and DuckDB 2.0.0. The lab's `setup.sh`, `check.sh` (failing before the solution), `solution.sh`, `check.sh` (passing) and `cleanup.sh` were run in that order. Not run on Ubuntu 24.04.

## Findings (October 2026, synthetic data, USD)

| Cause id | Amount | How found |
|---|---|---|
| `idle_staging` | 510.65 | six resources first billed on 1 Oct (`stg-vm-1..3`, `stg-db`, `stg-lb`, `stg-nat`); hourly meters only; load balancer 0.05 GB/day, NAT 0.2 GB/day; no owner tag |
| `nat_backup_traffic` | 352.58 (key 352.00) | `NAT-Data-Processed-GB` on `nat-prod`: Oct minus Sep; step of about 13 USD/day on 6 Oct = about 300 GB/day x 0.045 |
| `debug_logging` | 448.70 (key 443.59) | `Log-Ingestion-GB` on `logs-prod`: Oct minus Sep; step of about 18 USD/day on 9 Oct = about 37 GB/day x 0.50 |

All three are within 2 percent of the answer key (tolerance 5 percent).

Impact: 609.38 (Sep) to 1,937.73 (Oct), x3.2; cost per 1,000 orders 4.11 to 12.74. With the three causes removed the October bill would be about 631 (1,937.73 - 510.65 - 352.00 - 443.59 = 631.49), or 4.15 per 1,000 orders, in line with August and September.

## Reference script

`files/analyze.py WORKDIR solve` derives the amounts from the data only (it does not read the answer key): resources first seen in the latest month, and the month-over-month difference of two usage types. See the file for the 90-line implementation, and lesson section 7 for the equivalent DuckDB queries.

## Model incident note (excerpt)

> **Impact.** October cost 1,937.73 against 609.38 in September with flat orders; cost per 1,000 orders rose from 4.11 to 12.74.
> **Causes.** (1) Idle staging environment since 1 Oct, 510.65, partly untagged. (2) Nightly backups through the NAT gateway since 6 Oct, about 352. (3) Debug logging in production since 9 Oct, about 444 to 449.
> **Prevention.** Budget with 80 percent actual and 100 percent forecast alerts (engineering manager); anomaly alert on daily spend (platform engineer); required tags enforced at creation and `expires` on temporary environments, with weekly cleanup (platform team); a private endpoint for backup traffic (network engineer); debug log level that reverts automatically and an ingestion-volume alert (service owner with SRE).

## Marking notes

- Each cause amount within 5 percent; the three ids exactly as specified.
- Penalise double counting (reporting VM-Hours and DB-Instance-Hours as separate causes in addition to the staging resources).
- Every control needs an owner and a verification signal (alert, report, policy result).
- A blameless tone is part of the rubric.
- Accept DuckDB, Python, or a spreadsheet pivot table as the method; the check only tests the output files.
