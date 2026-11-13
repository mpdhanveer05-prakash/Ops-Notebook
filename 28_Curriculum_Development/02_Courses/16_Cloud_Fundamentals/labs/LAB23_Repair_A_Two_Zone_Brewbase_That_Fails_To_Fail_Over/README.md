# C16-LAB23: Repair a two-zone Brewbase that fails to fail over

**Lesson:** C16-L23 Troubleshooting: the failover that did not happen · **Time:** about 90 minutes · **Cost:** Free (no account, no network, no paid service) · **Broken start:** yes

## Objective

A two-zone Brewbase deployment misbehaves when zone A fails: many customers see errors for as long as the test runs, and the orders that succeed read back as not confirmed. Diagnose three planted faults from evidence, fix them, prove the fix with a drill, and write an incident note. Success means: fewer than 5 percent failed requests and no stale reads in the zone-loss drill, and `incident.md` that names the evidence.

## Environment and cost

- **What runs:** the same local stand-ins as C16-LAB21 (`files/minicloud.py`): a health-checking load balancer on port 18000, `api-a` (zone A) and `api-b` (zone B), a replica database `db-a` in zone A and the primary `db-b` in zone B, an `inventory-api` stub. They model behaviour; they are not the real services.
- **Scaled timing:** the syllabus symptom says ten minutes; here the drill takes 40 seconds and the timings are scaled down so you can iterate. The causes are the same.
- **The failure you inject:** at t=8 s zone A fails "grey": `api-a` keeps running (so a liveness probe still answers) but every order request fails, and the zone A database replica is lost.
- **Needs:** Bash (Linux, macOS, or Git Bash on Windows), Python 3.9 or newer, `curl`. Ports 18000, 18001, 18002, 18101, 18102, 18201. Do not run together with other minicloud labs.
- **Cost:** none.

## Prerequisites

C16-L21 and C16-L19 (health checks and readiness), and the text of C16-L23.

## The symptom (all you are told)

"After zone A failed in the drill, about 80 percent of requests failed for the rest of the test and the dashboard never showed zone A as unhealthy. Orders that did succeed showed the wrong status when the customer looked at them."

## Steps

### 1. Start the broken environment

```bash
bash setup.sh
bash check.sh
```

Run both from the lab folder (the one that holds `setup.sh`). `setup.sh` prints `LAB23 ready ... (broken start)`. `check.sh` fails at this point: that is the broken start. Then change to the working folder for the drill and the investigation: `cd ~/c16-lab23`. Scripts named `setup.sh`, `check.sh`, `solution.sh` and `cleanup.sh` are always run from the lab folder; `drill.sh` is run from the working folder.

### 2. Reproduce

```bash
cd ~/c16-lab23
bash drill.sh
```

Expected (typical; your numbers differ):

```text
t=8s   zone A fails: api-a impaired, db-a lost
t=20s  load balancer snapshot saved to lb_during.json
load result: {"total": 320, "failed": 254, "stale_reads": 66, "failed_pct": 79.38, "first_bad_s": 0, "last_bad_s": 39, "outage_window_s": 40}
```

Note two things: failures last to the end (the load balancer never reacted), and `stale_reads` is not zero. In this model each order is two requests (a write and a read) that the load balancer alternates, so the reads all land on the failed zone: the failure rate is higher than "half".

### 3. Gather evidence, one question at a time

1. **Does the load balancer think zone A is healthy?** `cat lb_during.json`. Look at `api-a`: `healthy`, `consecutive_bad`.
2. **What does it probe?** `cat lb.json`: the `health` block. Then probe by hand: `curl -s localhost:18001/` and `curl -s localhost:18001/readyz` while `api-a` is impaired. Which answer says the truth?
3. **If it did probe the right path, how fast would it react?** Multiply `interval_s` by `unhealthy_threshold`.
4. **Why are reads stale?** `cat cluster.json` and `curl -s localhost:18102/status` (look at `lag_s`). Look in `logs/api-a.jsonl` for `GET /orders/...` lines with status 404 and the error text.

Write your findings in a scratch file before changing anything.

### 4. Fix one thing at a time

After each change run `bash drill.sh` and compare the result; the load balancer re-reads `lb.json` every cycle and `orders-api` re-reads `cluster.json` on every request, so no restart is needed. A suggested order:

1. Change `order_reads` to `primary` in `cluster.json`. Expect: `stale_reads` becomes 0, but `failed_pct` stays near 80 percent, because `api-a` is still in rotation and still failing.
2. Change the health check path to `/readyz`. Expect: `api-a` is now removed, but only after about 20 seconds (1 second interval times 20 failures), so `failed_pct` falls to about 50 percent and the outage window is about 20 seconds. In `lb_during.json` (taken at t=20 s) `api-a` still shows `healthy: true` with a `consecutive_bad` count that has not yet reached the threshold.
3. Change the interval to `0.5` and `unhealthy_threshold` to `3` (detection time 1.5 seconds). Expect: `failed_pct` of about 3 to 4 percent and an outage window of 2 to 3 seconds.

Typical results from one run on the author's machine (yours differ a little):

| Configuration | failed_pct | stale_reads | outage_window_s |
|---|---|---|---|
| Broken start | about 78 to 80 | 63 to 72 | 40 |
| Reads fixed only | 80.0 | 0 | 32 |
| Reads and path fixed (20 s detection) | 48.4 | 0 | 20 |
| All three fixed | 3.4 | 0 | 2 |

The order matters for what you can *see*: if you fix the path and the threshold but leave reads on the replica, `failed_pct` stays near 80 percent, because every order status read goes to the replica in zone A, which was lost, so the reads fail on both zones' API instances (a hidden dependency on the failed zone). If you fix reads and the threshold but leave the path on `/`, `api-a` is never removed and `failed_pct` stays near 80 percent.

### 5. Write `incident.md`

Headings `Symptom`, `Cause`, `Fix`, `Prevention` (at least 120 words overall). Cause must name the evidence for each of the three faults: use the words `readyz`, `threshold` and `replica`. Prevention must be a control, not "be careful".

## Validation

```bash
bash check.sh      # from the lab folder
```

It fails at the broken start and passes when: the probe path is `/readyz`; detection time (interval times threshold) is 5 s or less; `order_reads` is `primary`; the drill was run with the current configuration; the drill placed at least 250 orders; failed requests are under 5 percent; stale reads are 0; at t=20 s the load balancer had removed `api-a` and kept `api-b`; `incident.md` has the four headings and names the three causes.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `both backends are not healthy before the drill` | The load balancer needs two good probes, or `db-a` is slow to restart | Wait and rerun; look at `curl localhost:18000/lb/status` and `logs/db-a.log` |
| `the configuration changed after the last drill` | You edited a file after the last drill | Run `bash drill.sh` again |
| Failures still high after fixing the path | Detection time still 20 s | Fix interval and threshold (step 4.2) |
| `FAIL ... did not open port` in setup | Port in use | `bash cleanup.sh`, retry |
| Stale reads remain | `cluster.json` still says `replica`; JSON syntax error | `python3 -m json.tool cluster.json` |
| Every backend unhealthy after you set the path with a command, and `lb.json` shows a path like `C:/Program Files/Git/readyz` | Git Bash rewrote the argument that starts with `/` | Edit `lb.json` in a text editor, or run that one command with `MSYS_NO_PATHCONV=1` (not for the lab scripts) |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

## Stretch goals

1. Put the failing zone behind a DNS name with a TTL of 300 seconds instead of the load balancer and estimate how long clients keep using the dead address.
2. Make `/readyz` of `orders-api` check `inventory-api`, rerun the drill with `inventory-api` stopped, and explain why a dependency-checking readiness probe can turn a partial failure into a total one.
3. Add a rule to the pipeline in your own words: "a change to health-check settings must include the computed detection time".
