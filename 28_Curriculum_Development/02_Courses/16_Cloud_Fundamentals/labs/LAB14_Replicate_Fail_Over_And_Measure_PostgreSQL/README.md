# C16-LAB14 Replicate, fail over and measure PostgreSQL

> Lesson: [C16-L14 Managed databases and choosing a data store](../../lessons/L14_Managed_Databases_And_Choosing_A_Data_Store.md) · Tier: `local-containers` · Cost: free · About 135 minutes · Status: draft

## Objective

Run a PostgreSQL primary and a streaming replica, write orders continuously, kill the primary, promote the replica, reconnect the writer, and **measure** two numbers: how many orders the customer was told were saved but are missing after failover (lost orders, which relate to RPO) and how long orders were refused (failover time, which relates to RTO). Do it once with asynchronous replication and once with synchronous replication, then compare with what a managed multi-zone database promises.

## Two paths (read this first)

| Path | Needs | Status |
|---|---|---|
| **A. Compose (the real exercise)** | Docker with the Compose plugin, about 1 GB RAM, internet once to pull the `postgres` image | Scripts were **not run** by the authors (no Docker available). Expect to fix small problems on the first run and report them. |
| **B. Simulation (offline fallback)** | Python 3 only | `files/replsim.py` models the arithmetic of replication lag and failover. It was run and checked. It is a model: it teaches the relationships, not the behaviour of PostgreSQL. |

Both paths produce the same result files, and `check.sh` accepts either (it records which one you used). Prefer path A; use B if you cannot run Docker, or after A to check your numbers against the model.

## Environment and cost

Free. All passwords in the Compose file are lab-only values for a throwaway local environment: never reuse them. Nothing connects to a cloud account.

## Prerequisites

C16-L14 read; C16-L13 not required for this lab. Docker and `docker compose` for path A.

## Steps

### Step 1: start the environment

```bash
cd ~/c16-labs/LAB14_Replicate_Fail_Over_And_Measure_PostgreSQL      # wherever the lab folder lives
bash setup.sh
```

Path A expected: `Replica is streaming. Work in ~/c16-lab14/files ...`. Path B: `Docker Compose not found. Use the simulation path ...`. `bash check.sh` must FAIL now (no results yet).

### Step 2 (path A): look at the replication

```bash
cd ~/c16-lab14/files
docker compose exec -T primary psql -U postgres -d brewbase -c "SELECT application_name, state, sync_state FROM pg_stat_replication"
docker compose exec -T replica psql -U postgres -d brewbase -c "SELECT pg_is_in_recovery()"
```

Expected: one row with `application_name = replica1`, `state = streaming`, `sync_state = async`; the replica answers `t` (it is in recovery, meaning a standby that accepts only reads).

### Step 3 (path A): asynchronous run

In terminal 1 start the writer (it inserts orders and logs every acknowledged id):

```bash
bash ~/c16-lab14/files/writer.sh
```

In terminal 2, let it run for about 20 seconds, then create replication lag on purpose and crash the primary:

```bash
cd ~/c16-lab14/files
docker compose pause replica         # the standby stops receiving; the primary keeps acknowledging writes (asynchronous)
sleep 5
docker compose kill primary          # abrupt failure, like a lost host
docker compose unpause replica       # the replica comes back but the primary is gone; the last 5 seconds of orders never arrived
docker compose exec -T replica psql -U postgres -c "SELECT pg_promote()"
```

Expected: `pg_promote` returns `t`. In terminal 1 the writer first fails against the primary, tries the replica (which refuses writes until promoted), and then continues on the promoted replica. Wait 10 seconds, stop the writer with Ctrl-C, and measure:

```bash
bash ~/c16-lab14/files/measure.sh async
```

Expected: `LOST_ORDERS` greater than 0 (the orders acknowledged during the paused window), and `FAILOVER_SECONDS` equal to roughly the time from the first failed insert to the first acknowledged insert on the replica, which **includes the seconds you took to type the promote command**. Note that.

### Step 4 (path A): synchronous run

Reset the environment, make the standby synchronous, and repeat:

```bash
cd ~/c16-lab14/files
docker compose down -v && docker compose up -d && sleep 20
docker compose exec -T primary psql -U postgres -c "ALTER SYSTEM SET synchronous_standby_names = 'replica1'"
docker compose exec -T primary psql -U postgres -c "SELECT pg_reload_conf()"
docker compose exec -T primary psql -U postgres -d brewbase -c "SELECT application_name, sync_state FROM pg_stat_replication"
```

Expected: `sync_state = sync`. Start the writer again and repeat the pause, kill, unpause and promote sequence from step 3. This time the writer **stalls** while the replica is paused (commits wait for the standby, and the writer's 3-second timeout counts these as failures), so no order is acknowledged without being on the replica. Measure with `bash ~/c16-lab14/files/measure.sh sync`; expected `LOST_ORDERS=0`. Compare the writer's behaviour during the pause: that stall is the price of synchronous replication.

### Step 5 (path B instead of steps 2 to 4)

```bash
python3 ~/c16-lab14/files/replsim.py --mode async --rate 40 --lag-ms 250 --out ~/c16-lab14/results-async.txt
python3 ~/c16-lab14/files/replsim.py --mode sync --rate 40 --rtt-ms 2 --out ~/c16-lab14/results-sync.txt
```

Change `--lag-ms`, `--rate` and the three failover times, and record how `LOST_ORDERS` follows the rule lost is roughly rate x lag (seconds).

### Step 6: write comparison.md

Create `~/c16-lab14/comparison.md` with three headings: `## Measured` (your numbers from both modes), `## Managed service promise` (what the documentation of one provider's multi-zone managed relational database says about replication type, failover time and the SLA; cite the URL and date, and say "check current documentation" if you could not look it up) and `## Conclusion` (RPO and RTO for each mode and your choice for Brewbase orders).

### Step 7: validate

```bash
bash check.sh
```

Expected: all `PASS` lines, including `synchronous mode lost 0 acknowledged orders`.

## Validation

`check.sh` reads the two result files and `comparison.md`: it checks that modes match, that the numbers are well-formed, that the synchronous run shows zero lost orders, and that the comparison discusses RPO and RTO. It cannot prove you ran Compose; the evidence is the `SOURCE=` line and your own explanation.

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| `setup.sh`: the replica never reaches `streaming` | `docker compose logs replica` and `logs primary`; common causes: the replication line missing from `pg_hba.conf` (it is added by `primary-init.sh` only on first initialisation, so run `docker compose down -v` and start again), wrong image tags, or low memory |
| `pg_basebackup: error: connection to server ... failed` | the primary was not healthy yet; wait and retry |
| `psql: error: ... role "replicator" ... password authentication failed` | the password in `replica-entrypoint.sh` must equal the one in `primary-init.sh` |
| `pg_promote` fails with `recovery is not in progress` | the replica was already promoted, or the container restarted as a primary |
| Writer shows no stall in sync mode | `synchronous_standby_names` not applied; check `sync_state` in `pg_stat_replication` |
| `LOST_ORDERS=0` in async mode | no lag was created; make sure you paused the replica before killing the primary and that the writer kept writing |
| The measured failover is large | it includes your own typing time; the model separates detection, promotion and reconnection |

## Cleanup

```bash
bash cleanup.sh      # compose down -v, removes the working folder
docker ps -a         # no leftover containers from this lab
```

## Stretch goals

- Add `docker compose exec -T replica psql ... -c "SELECT pg_last_wal_receive_lsn(), pg_last_wal_replay_lsn()"` before the failure and relate the difference to lag.
- Use a small connection pooler (for example PgBouncer) as the single endpoint and make the writer reconnect to it after failover.
- Run the simulation with a 2,000 ms lag and 100 orders per second and explain what changes for RPO.
