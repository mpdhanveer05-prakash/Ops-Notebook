# C16-L14 Managed databases and choosing a data store: reference solution

Verification status: the simulation path below was run on 2026-11-13 (Windows 11, Git Bash, CPython 3.13); the numbers are the real output of `files/replsim.py` with its default seed (7) and the failover times 5 s detection, 2 s promotion, 3 s reconnection unless stated. The Docker Compose path was **not run** (no Docker on the authoring machine), so no real PostgreSQL measurement is included; a learner on the Compose path will see different numbers and should compare them with `rate x lag`. The provider comparison text is a template: the authors did not read provider documentation for this solution, and any real answer must cite the page and date.

## Part 1: result files (simulation path)

```text
results-async.txt                     results-sync.txt
MODE=async                            MODE=sync
ORDERS_ACKNOWLEDGED=400               ORDERS_ACKNOWLEDGED=400
LOST_ORDERS=11                        LOST_ORDERS=0
FAILOVER_SECONDS=10.0                 FAILOVER_SECONDS=10.0
ORDERS_REFUSED_DURING_FAILOVER=400    ORDERS_REFUSED_DURING_FAILOVER=400
ACK_LATENCY_MS=0.0                    ACK_LATENCY_MS=2.0
SOURCE=simulation                     SOURCE=simulation
```

`bash solution.sh` writes these files and a sample `comparison.md`; `bash check.sh` then prints only PASS lines (run on 2026-11-13).

## Part 2: variation table (simulation, seed 7)

| Run | Mode | Write rate | Lag or RTT | Detection | Lost orders | Failover s | Refused orders | What changed and why |
|---|---|---|---|---|---|---|---|---|
| 1 | async | 40/s | 250 ms | 5 s | 11 | 10.0 | 400 | Baseline: loss about rate x lag = 10 |
| 2 | async | 100/s | 250 ms | 5 s | 22 | 10.0 | 1000 | Higher rate: more orders fall inside the lag window; refused orders also rise with the rate |
| 3 | async | 40/s | 1000 ms | 5 s | 37 | 10.0 | 400 | Longer lag: more lost orders (about 40 expected; the jitter makes it 37) |
| 4 | async | 40/s | 250 ms | 15 s | 11 | 20.0 | 800 | Slower detection: failover and refused orders double, lost orders unchanged: RPO and RTO are independent |
| 5 | sync | 100/s | 2 ms | 5 s | 0 | 10.0 | 1000 | Synchronous: no loss; the price is 2 ms on every acknowledgement |

## Part 3: comparison.md (sample)

```markdown
# Failover comparison

## Measured
Asynchronous (simulation, 40 orders/s, 250 ms lag): 11 acknowledged orders missing after failover. Synchronous (2 ms round trip): 0 missing, with 2 ms added to each commit and a stall if the standby does not answer. Failover 10 s (5 detect + 2 promote + 3 reconnect, assumed values), refusing about 400 orders at 40/s.

## Managed service promise
(Template: cite the provider documentation page and the date read.) Multi-zone managed PostgreSQL services describe a standby in another zone that is kept in sync, automatic failover, and a stable endpoint name that is re-pointed; failover time is documented as a range that depends on engine and configuration. Not checked by the author of this sample.

## Conclusion
RPO: async about rate x lag (here 0.25 s of orders); sync near zero. RTO: dominated by detection and reconnection, not by promotion. For Brewbase orders choose a synchronous standby in a second zone; use an asynchronous read replica only for reporting.
```

## Part 4: topology-recommendation.md (sample)

Production: managed PostgreSQL with a synchronous multi-zone standby; one asynchronous read replica for manager reports; an endpoint name for the application. Proposed objectives: RPO under 5 seconds (the design gives near zero), RTO under 2 minutes. Monitoring: replication lag in seconds and bytes, connection count against `max_connections`, primary health checks, age of the newest backup and storage free. Quarterly tests: kill the primary in staging and record lost orders and failover seconds; restore a backup to a new instance and time it. Development: a single small instance without a standby.

## Marking notes

- Full marks need: both result files; at least three variations with explanations that connect lag and rate to lost orders and detection and reconnection to failover time; a comparison that keeps RPO and RTO separate; a dated source or an explicit "not checked"; a recommendation with concrete numbers and at least three signals.
- Common errors: saying synchronous replication has no downside; reporting failover time as data loss; claiming laptop numbers apply to a provider; recommending a read replica as the HA mechanism; no monitoring of lag.
- A learner on the Compose path should note that their `FAILOVER_SECONDS` includes their own typing time, and may show a non-zero async loss only if they created lag with `docker compose pause replica`.
