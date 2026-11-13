# C16-LAB22: Timed backup and restore against RTO and RPO targets

**Lesson:** C16-L22 Disaster recovery, RTO and RPO · **Time:** about 150 minutes · **Cost:** Free (no account, no network, no paid service)

## Objective

Derive recovery targets for Brewbase services from a business impact analysis, choose a backup and log-shipping schedule, simulate the loss of the orders database volume, restore it, and compare the measured data loss (RPO) and the estimated recovery time (RTO) with your targets. Then show that a replica is not a backup by recovering from a bad delete with a point-in-time restore, and pick the cheapest DR strategy for three business scenarios. Success means `bash check.sh` prints only `PASS` lines and your `runbook.md` is something a colleague could follow.

## Environment and cost

- **What runs:** `files/drlab.py`, a small model written for this course. The "database" is SQLite, the "WAL" is a JSON-lines change log shipped to a folder that stands for an object-storage bucket, and the "replica" is a second SQLite file that receives every change at once. It teaches the logic of base backup, log shipping, point-in-time restore and the RTO/RPO arithmetic. It is **not** PostgreSQL: its speeds are not PostgreSQL speeds and its commands are not PostgreSQL commands (the lesson shows the PostgreSQL equivalents as illustrations; they were not run for this lab).
- **Time in the model:** a four-hour trading period is generated as *virtual* time, so it takes about two seconds. Restore steps are timed with the real clock.
- **Needs:** Bash (Linux, macOS, or Git Bash on Windows) and Python 3.9 or newer. No network, no extra packages. About 10 MB of disk.
- **Cost:** none. Do not point this at a real database.

## Prerequisites

C16-L21 (high availability and replicas), C16-L13 (object storage) and the text of C16-L22.

## Business facts for the BIA (invented for this exercise)

Brewbase takes about 150,000 orders a month at an average of 240 INR, with shops open 12 hours a day for 30 days (360 hours): about 420 orders an hour while open on average, and about 600 at the lunch peak. Components and what happens when each is down:

| Service | What the business loses |
|---|---|
| `orders-api` | No orders can be taken: about 100,000 INR of sales per open hour on average (about 144,000 at the lunch peak) |
| `orders-db` | Same, and every order that was acknowledged but lost must be remade or refunded |
| `inventory-api` | Shops can sell for hours on stale stock figures; staff correct it by hand |
| `web-menu` | A cached copy of the menu is good enough for hours |
| `notifications-worker` | Messages arrive late; no sales lost |
| `reporting` | Managers wait until tomorrow; it can be rebuilt from orders |

The three DR scenarios for step 7:

| Id | Scenario | Target RTO | Target RPO |
|---|---|---|---|
| S1 | Shop ordering during opening hours | 30 minutes | 5 minutes |
| S2 | Manager reporting dashboard | 24 hours | 24 hours |
| S3 | Loyalty-points ledger | 4 hours | 15 minutes |

Lab rubric for strategies (illustrative figures used only by this lab's checker; real figures depend on design and provider):

| Strategy | Typical best RTO | Typical best RPO | Cost, percent of one production environment |
|---|---|---|---|
| backup-and-restore | 240 min | 60 min | 5 to 10 |
| pilot-light | 60 min | 15 min | 15 to 25 |
| warm-standby | 15 min | 5 min | 40 to 60 |
| active-active | 1 min | 0 | 100 to 200 |

## Steps

### 1. Start the workspace

```bash
export C16_LAB22_DIR="$HOME/c16-lab22"     # optional; this is the default
bash setup.sh
cd ~/c16-lab22
```

Expected: `LAB22 ready in ...`. You have `schedule.json` (a starter that does **not** meet a sensible RPO), empty `bia.csv` and `strategies.csv` with header rows, `runbook.json`, `drlab.py` and `run.sh`.

### 2. Business impact analysis: `bia.csv`

Columns `service,tier,rto_min,rpo_min,reason`. Fill one row per service from the table above. Tier 1 is the most critical. A stricter tier must never have a looser RTO or RPO than a less critical tier. `orders-db` must be tier 1 with an RPO of 15 minutes or less; `reporting` must be tier 3. Give each row a one-sentence reason in business terms, not technical terms.

### 3. Targets: `targets.json`

Copy the `orders-db` numbers: `{"rto_minutes": ..., "rpo_minutes": ...}`. Decide them now, before measuring. Write down your prediction of the measured RPO for your schedule.

### 4. Run the baseline with the starter schedule

```bash
bash run.sh volume-loss
```

Expected (typical; your timings differ):

```text
INCIDENT t=12599.75: the database volume and its replica are gone
simulated 24599 orders; 4 base backups, ... shipped log segments; ... records only in the lost local log
restored from base 10800.0 + ... log records in 0.1 s (base fetch 0.04 s, replay 0.1 s)
{"scenario": "volume-loss", ... "measured_rpo_s": ..., "orders_lost_at_disaster": ...}
wrote report_volume_loss.json
```

With the starter schedule (log shipped every 1800 s) the measured RPO is about 1800 seconds (the last shipment was at t=10800 s and the disaster is at t=12599.75 s). **Why:** a change exists in the archive only after it is shipped; everything since the last shipment lived only on the lost volume.

### 5. Tune the schedule

Edit `schedule.json`: `base_backup_every_s` (how often a full copy is taken) and `wal_ship_every_s` (how often the change log is shipped). Rerun `bash run.sh volume-loss` until the measured RPO is within your target. Note what each setting controls: the shipping interval sets the RPO; the base-backup interval sets how much log must be replayed (part of RTO) and how much storage is used. Fill `runbook.json` with your honest estimates in minutes for `detect_min`, `decide_min`, `provision_min` and `validate_min` (all greater than zero).

The checker computes the estimated RTO as: your four estimates plus the time to restore a 50 GB database at the lower of your measured fetch speed and an assumed 100 MB/s, plus the measured replay time. That is a model. It is correct in structure and optimistic in detail; the runbook step "Gaps" should say so.

### 6. Replication is not a backup

```bash
bash run.sh bad-delete 8999.5
cat audit.log
```

The model runs the same trading period, but at t=9000 s an operator deletes every order of shop 7. The replica applies the delete at once. Read `audit.log` to find the time of the bad change, then restore to a moment just before it (the command above uses 8999.5; try other times and see what happens when you restore to a time after 9000). Expected: `orders_missing: 0`, `shop7_rows_in_restore` about 1500 and `shop7_rows_in_replica` about 50 (only the orders placed after the delete). Explain in one sentence why a replica cannot protect you here.

### 7. Strategies: `strategies.csv`

Columns `scenario,strategy,cost_percent_of_production,reason`; rows S1, S2, S3. Choose, for each scenario, the cheapest strategy whose typical RTO and RPO (rubric above) meet the targets, give a cost percentage inside the rubric range, and write a reason of at least 8 words.

### 8. Write the runbook: `runbook.md`

Headings `Trigger`, `Steps`, `Measured results`, `Gaps`, at least 150 words. Steps are numbered and each has an owner or a role; Measured results quotes your numbers; Gaps states what the model cannot tell you (for example: no real database, no real network, restore speed assumed, the archive must be protected from the same credentials that run production).

## Validation

```bash
bash check.sh
```

Run from the lab folder. It verifies: the BIA is consistent; targets match the `orders-db` row and are within limits; the volume-loss run used your current schedule; the measured RPO is within target; the estimated RTO is within target; the point-in-time restore recovered every order and held more shop 7 orders than the replica; each scenario's strategy is the cheapest that meets the targets with a cost in range; and the runbook has its four sections.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `schedule.json changed after the last volume-loss run` | You edited the schedule after the last run | Rerun `bash run.sh volume-loss` |
| `measured RPO ... exceeds the target` | Shipping interval too long | Lower `wal_ship_every_s` (the measured RPO is about the interval) |
| `estimated RTO ... exceeds` | Slow disk or generous estimates | Reduce estimates only if you can justify them, or relax the RTO within the limits and say why |
| `schedule intervals must be at least 1 second` | Value too small | Use 1 or more |
| `the restore target is not before the bad change` | You restored to a time at or after t=9000 | Restore to a time before 9000, using `audit.log` |
| `python3: command not found` on Windows | Interpreter name | `PYTHON=python bash run.sh volume-loss` |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

Removes `~/c16-lab22`. No processes were started and nothing else was created.

## Stretch goals

1. Add a third scenario to `drlab.py`: the backup bucket's objects are deleted along with the database (ransomware). Describe which control (versioning, object lock, a separate account) would have saved you, and why this is outside the model.
2. Change the assumed restore throughput from 100 MB/s to 20 MB/s and find the database size at which backup-and-restore stops meeting a 4-hour RTO.
3. Compute the monthly storage of your schedule for a 50 GB database with 5 GB of log per day and a 30-day retention, using your chosen provider's calculator, and add it to the runbook.
