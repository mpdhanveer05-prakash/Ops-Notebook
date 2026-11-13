# C16-LAB21: Lose a zone, keep taking orders

**Lesson:** C16-L21 Designing for high availability · **Time:** about 135 minutes · **Cost:** Free (no account, no network, no paid service)

## Objective

Calculate the availability of a one-zone and a two-zone Brewbase design, then prove the two-zone design by killing "zone A" while orders are flowing, promoting the zone B database replica, and measuring the errors, the outage and the orders lost. Success means: `availability.json` matches the arithmetic, you set an outage target before you measured, the measured outage is inside your target, and `explanation.txt` explains what you saw.

## Environment and cost

- **What runs:** `files/minicloud.py` starts small local processes on `127.0.0.1`: zone A (`api-a`, `db-a` primary), zone B (`api-b`, `db-b` replica with 0.3 s replication lag), a shared `inventory-api` stub, and a health-checking load balancer on port 18000. They model the behaviour of Brewbase services and a cloud load balancer; they are not the real Brewbase containers, and killing a process models a zone failure but not a real data-centre fault. (The syllabus describes two Compose projects; this offline version needs only Python.)
- **Needs:** Bash (Linux, macOS, or Git Bash on Windows), Python 3.9 or newer, `curl`.
- **Ports used:** 18000, 18001, 18002, 18101, 18102, 18201 on 127.0.0.1. Do not run it together with other minicloud labs (LAB19, 20, 23).
- **Cost:** none. Nothing leaves your machine.
- **Simplification to know about:** `inventory-api` runs "outside" both zones, so it survives the drill. In a real design it is another component that needs its own redundancy (see the stretch goals).

## Prerequisites

C16-L14 (a replicated PostgreSQL), C16-L20 (load balancing and autoscaling), and the text of C16-L21.

## What you will build

```text
              client ──> load balancer :18000 (probes /readyz every 0.5 s, 3 failures = out)
                              ├──> Zone A: api-a :18001 ──> db-a :18101 (primary) ──replicates, lag 0.3 s──┐
                              └──> Zone B: api-b :18002 ──> same cluster.json                               v
                                                                           Zone B: db-b :18102 (replica)
 inventory-api :18201 (shared stub)
```

## Steps

### 1. Calculate before you measure

The component figures are exercise assumptions, not provider SLAs: load balancer 0.9999, one `orders-api` instance 0.995, database 0.999.

Design 1 (one zone): the load balancer, one `orders-api` and one database in series. Design 2 (two zones): the load balancer counted once, two `orders-api` copies in parallel, and a database with a standby (two copies in parallel, assuming failover works perfectly). Write the results in `~/c16-lab21/availability.json` after step 2:

```json
{"one_zone": 0.0, "two_zone": 0.0, "two_zone_downtime_min": 0.0}
```

Hints: serial availability is the product; `n` copies in parallel give `1 - (1 - a)^n`; downtime in a 730-hour month is `(1 - A) * 730 * 60` minutes. Expected: about 0.99391 (about 267 minutes a month) for design 1 and about 0.99987 (about 5.5 minutes) for design 2. Check yours with `python3 -c "print(0.9999*0.995*0.999)"`.

### 2. Start the stack and look at it

```bash
bash setup.sh
cd ~/c16-lab21
curl -s localhost:18000/lb/status
curl -s -X POST -d '{"item":"latte"}' localhost:18000/orders; echo
curl -s localhost:18102/status; curl -s localhost:18101/status
```

Expected: `LAB21 ready ... (healthy backends: 2)`; both backends `"healthy": true`; an order `201` with `CONFIRMED`; `db-a` is `primary`, `db-b` is `replica`. Define the helper once: `mc() { python3 "$HOME/c16-lab21/minicloud.py" "$@"; }` (use `python` if needed).

### 3. Set your target

Before running the drill write `~/c16-lab21/targets.json`, for example:

```json
{"max_outage_seconds": 20, "max_failed_pct": 40}
```

The check requires an outage target of 30 seconds or less and a failed-request target of 50 percent or less. Write what you think will happen and why.

### 4. Run the drill

```bash
bash drill.sh
```

It places 8 orders per second for 40 seconds. At t=8 s it kills zone A (`api-a` and `db-a`). After 5 seconds (your detection and decision time) it promotes `db-b` and points both API replicas at it. Typical output (your numbers differ a little):

```text
t=8s   KILL zone A (api-a, db-a)
t=13s  promote db-b
acknowledged orders: 237   lost at failover (replication lag): 2
load result: {"total": 320, "failed": 91, "stale_reads": 0, "failed_pct": 28.44, "first_bad_s": 8, "last_bad_s": 19, "outage_window_s": 12}
```

**Why these numbers:** after zone A dies, `api-b` is still running but its `/readyz` fails (the primary database is gone), so the load balancer removes it and no backend is healthy until the promotion and two good probes. Orders acknowledged in the last 0.3 seconds before the kill had not yet reached the replica: that is the RPO of asynchronous replication.

### 5. Try a slower decision

Reset (from the lab folder, the one that holds `setup.sh`) and repeat with a slower response, as if the on-call person took longer:

```bash
bash cleanup.sh && bash setup.sh && cd ~/c16-lab21
PROMOTE_AFTER=20 bash drill.sh
```

Expected: the outage window grows by roughly the extra 15 seconds and `failed_pct` rises. Write one sentence on what automatic promotion would buy. Then reset once more and run the 5-second version again so that the final results are the ones that meet your target.

### 6. Explain what you saw

Write `~/c16-lab21/explanation.txt` (at least 40 words) covering: why the load balancer had no healthy backend for a while (health check), what the promotion did, and why some acknowledged orders were lost (replication lag and RPO).

## Validation

Run from the lab folder:

```bash
bash check.sh
```

It checks: the availability numbers recomputed; your targets are set and demanding; the drill ran to the end with at least 250 orders; the zone loss was visible in the results; the measured outage and failed percentage are within your targets; fewer than 10 percent of acknowledged orders were lost; the load balancer now serves from zone B only; `db-b` is primary; the explanation mentions the health check, promotion and lag or RPO.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL ... did not open port` in setup | A port is in use (another lab or an earlier run) | `bash cleanup.sh`, retry; or find the process on that port |
| `db-b is 'primary', not a replica` | You ran the drill twice without resetting | `bash cleanup.sh && bash setup.sh` |
| `measured outage ... exceeds your target` | Target too tight for a 5-second decision time, or the machine is slow | Lower `PROMOTE_AFTER` or relax the target within the allowed range, and say why |
| 0 failures | Zone A was not killed | Check `mc stack ps --dir ~/c16-lab21`; `api-a` and `db-a` must be stopped |
| Windows: path errors | Windows Python and Git Bash paths | The scripts convert with `cygpath -m`; run from Git Bash, or use WSL |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

Stops every process and removes `~/c16-lab21`.

## Stretch goals

1. Put `inventory-api` in zone A only (add it to the killed processes) and see what happens to order placement. Then make `orders-api` accept the order and mark the inventory reservation "pending" when inventory is unavailable (graceful degradation). Describe the trade-off.
2. Add a third availability design where the database promotion is manual and takes 15 minutes. Compute the effective downtime in a year with 2 zone failures and compare it with the formula result.
3. Move the load balancer health `interval_s` to 5 seconds and measure how the outage window changes; explain with detection time = interval times unhealthy threshold.
