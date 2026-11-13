# C16-L22 Disaster recovery, RTO and RPO: reference solution

The lab measurements below were produced on 2026-11-13 on the author's machine (Windows, Git Bash, CPython 3.13) by running `bash run.sh volume-loss` with each schedule. The prices are invented. The cost arithmetic was checked with Python. The model is not PostgreSQL.

## Part 1: the backup bill

Stored volume (30-day retention):

- Base backups: 50 GB x 30 = 1,500 GB
- Change log: 5 GB x 30 = 150 GB
- Total: 1,650 GB

| Line | Quantity | Price | Monthly |
|---|---|---|---|
| (a) Primary-region storage | 1,650 GB-months | 0.02 | 33.00 |
| (b) Recovery-region storage | 1,650 GB-months | 0.025 | 41.25 |
| (b) Cross-region transfer | (50 + 5) GB x 30 days = 1,650 GB | 0.02 | 33.00 |

- **(a) primary region only: 33.00 per month.**
- **(b) primary plus recovery region: 33.00 + 41.25 + 33.00 = 107.25 per month.**
- **Ratio (b)/(a): 107.25 / 33.00 = 3.25.**

Note what the result says: the cross-region copy more than triples the bill, and one third of its cost is transfer. Compression and incremental backups would reduce all three lines; verify the real prices, retrieval and transfer fees for your provider (check the current documentation).

## Part 2: the ransomware tabletop (attacker holds every production credential)

| Copy | Survives? | Why |
|---|---|---|
| 1. Volume snapshot in the same account | No | Production credentials can delete snapshots |
| 2. Backup bucket in the same account, no versioning | No | The attacker deletes or overwrites the objects |
| 3. Versioned bucket in the same account | Mostly no | Versions help against overwrites, but credentials that may delete versions or change the policy can destroy them |
| 4. Copy in a second region, same account | No | Same account, same credentials; the region does not matter to an attacker with account access |
| 5. Copy in a second account, object lock on, written by a write-only role | **Yes** | Production credentials cannot reach the other account, cannot delete locked objects before retention ends, and the backup job role cannot delete |

The two changes that matter most: **a separate account for the backups** and **immutability (object lock or an equivalent retention policy)** with a **write-only** backup role. Region copies add protection from site loss, not from malice.

## Part 3: three schedules tested in the lab

Disaster at t = 12,599.75 s (a quarter of a second before 12,600, a multiple of every interval below that divides 1,800).

| Base backup every | Log shipped every | Measured RPO | Orders lost | Log records replayed | Replay time |
|---|---|---|---|---|---|
| 3,600 s | 120 s | 120.25 s | 240 | 3,360 | 0.24 s |
| 3,600 s | 60 s | 60.25 s | 120 | 3,480 | 0.38 s |
| 21,600 s | 60 s | 60.25 s | 120 | 25,079 | 2.25 s |

(Replay times are real-clock measurements; yours differ. The RPO and record counts are deterministic.)

**Chosen schedule: base backup every 3,600 s, log shipped every 60 s.** The RPO is set by the shipping interval: 60.25 s is far inside the 300 s target and it loses 120 orders at 2 orders per second, compared with 240 for 120-second shipping; 300-second shipping would be exactly at the limit with no margin. The base-backup interval changes the replay, not the RPO: moving from 3,600 s to 21,600 s kept the RPO the same but multiplied the replayed records from 3,480 to 25,079, so a less frequent base backup would be cheaper to store (one fewer 50 GB copy per hour of the interval, in a real database) and slower to recover from. The price of the choice is 1,440 log objects a day (one per minute) and 24 base backups a day if every hourly base backup were a full copy; in a real system you would use incrementals or snapshots for the hourly base, and you would check request charges.

## Part 4: assumptions that could be false

- Restore speed of 100 MB/s (it depends on the instance, the storage and the network).
- The log is complete and uncorrupted, and the object lock cannot be removed by the attacker (check how the provider's policy modes work).
- The model's database and change rates stand for a production database (2 orders per second, 4 MB in the lab).
- The recovery region has capacity and the account is not the thing that was lost.

## Marking notes

| Criterion | Full marks |
|---|---|
| Arithmetic | 1,650 GB; 33.00; 107.25; ratio 3.25, shown stepwise with the prices stated |
| Tabletop | Five copies, a clear reason each, immutable separate-account copy survives, two top controls |
| Lab schedules | Three schedules with measured RPO = interval minus 0.25 s (within 1 s), orders lost and records replayed from real runs |
| Defence | Distinguishes shipping (RPO) from base interval (replay and storage), meets 300 s with margin |
| Honesty | Assumptions stated; no provider claim without "check the current documentation" |

Common faults: counting only one retention copy of the base backup; forgetting transfer; saying a region copy defeats ransomware; claiming the base-backup interval changes the RPO.
