# C16-LAB20 Build a tiny autoscaler for orders-api

> Lesson: [C16-L20 Scalability and elasticity](../../lessons/L20_Scalability_And_Elasticity.md) · Tier: `local-containers` in the syllabus; delivered as local processes (see below) · Cost: free · About 90 minutes · Status: draft · Automation: full

## Objective

Run `orders-api` replicas behind a load balancer, generate load, and write a Python control loop that scales the replica count between 2 and 6 from request latency, with cooldowns. Success: the replica count follows the load profile without flapping, fewer than 5 percent of orders fail, and you can name the managed cloud service that replaces your script.

## Environment and cost

- **What runs:** `minicloud.py` starts a database node, two `orders-api` replicas and a health-checking load balancer on `127.0.0.1` (ports 18000, 18001, 18002, 18101 and 18003 and up for replicas your autoscaler adds). Each replica serves one request at a time and each request takes about 100 ms of simulated work, so a replica handles roughly ten requests per second. These are standard-library Python stand-ins, not Compose containers (the syllabus describes a Compose stack; the control loop you write has the same structure either way).
- **Needs:** Bash (Linux, macOS, or Git Bash on Windows), Python 3.9 or newer, `curl`. If your interpreter is called `python`, run `export PYTHON=python` first.
- **Cost:** none. No account, no network, no secret. Nothing leaves your machine.
- **One lab at a time:** other C16 labs use the same ports (18000 and following). Run `bash cleanup.sh` of any other lab before starting this one, or setup will report a port conflict or, worse, talk to the wrong stack.

## Prerequisites

C16-L19 (the load balancer, readiness and metrics) and the lesson text of C16-L20.

## What you will have

```text
~/c16-lab20/
  autoscaler.py       the loop; the starter has decide() and four numbers left as TODO
  run_test.sh         starts your autoscaler, runs the load profile (about 70 s), prints the results
  stack.json lb.json cluster.json   stack definition, load balancer config (your loop rewrites lb.json)
  autoscaler.log      one JSON line per sample and per scale event
  load.json           the load generator's result
  explanation.txt     you write
```

## Steps

### 1. Start the stack

```bash
bash setup.sh
cd ~/c16-lab20
```

Expected: `LAB20 ready in ...: 2 replicas behind http://127.0.0.1:18000 (healthy: 2). Edit .../autoscaler.py, then run: bash run_test.sh`. Check the metric your loop will read:

```bash
curl -s localhost:18000/lb/status
```

Look for `avg_ms` (average latency over the last 5 seconds) and `requests`.

### 2. Record the baseline

```bash
bash run_test.sh
```

Takes about 70 seconds. The load profile is 8 s at 3 orders per second, 14 s at 9, 26 s at 14, then 26 s at 3 (592 orders). With the starter's empty `decide()` expect heavy failure, for example:

```text
autoscaler decisions:
load result: {"total": 592, "failed": 284, "stale_reads": 0, "failed_pct": 47.97, "first_bad_s": 26, "last_bad_s": 49, "outage_window_s": 24}
```

(Your numbers will differ.) Run `bash check.sh` from the lab source folder; it must **fail** (no scaling happened).

### 3. Write the policy

Open `autoscaler.py`. Fill in the four numbers and write `decide()` (see the docstring and section 7.3 of the lesson):

- scale out by one when `avg_ms` is above your out-threshold and the out-cooldown has passed;
- scale in by one when `avg_ms` is below your in-threshold, the in-cooldown has passed, **and** load has really fallen (the per-replica request rate `(requests / 5) / current` is low), because latency drops as soon as a replica is added;
- keep a dead band between the two thresholds; scale out fast, scale in slowly.

Read `autoscaler.log` from your baseline run to choose the numbers: idle latency is about 120 ms, saturated latency is in the seconds.

### 4. Test and iterate

```bash
bash run_test.sh
```

Read the `scaled A -> B` lines and the load result. Aim for: peak of four or more replicas, never outside 2 to 6, direction changes only once (up, then down), back to two or three at the end, fewer than 5 percent failed. If it flaps, widen the dead band or lengthen the in-cooldown; if it fails many orders, shorten the out-cooldown or add a bigger step for large breaches.

### 5. Explain the cloud equivalent

Write `explanation.txt` (at least 30 words) naming the managed service that replaces your script in AWS, Azure or Google Cloud (an Auto Scaling group, a Virtual Machine Scale Set, or an autoscaled managed instance group) and at least two things it does that your script does not (health replacement, zone spreading, warm-up, connection draining, several policy types). Check current provider documentation for exact names.

## Validation

From the lab source folder:

```bash
bash check.sh
```

Expected when finished:

```text
PASS scaled out to 4 replicas under load
PASS replica count stayed between 2 and 6
PASS no flapping: direction changed 1 time(s) (up then down is expected)
PASS scaled back in after the load dropped (ended at 2)
PASS fewer than 5 percent failed requests (0.00%)
PASS explanation.txt names the managed cloud service
```

(The first line may read a different peak, 4 or higher.)

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL ... did not open port 1800x` | A previous run or another lab still holds the port | `bash cleanup.sh`; stop other labs' stacks |
| `no results: edit autoscaler.py and run 'bash run_test.sh' first` | `run_test.sh` has not produced `autoscaler.log` and `load.json` yet | Run it |
| Peak is only 3 | Out-threshold too high or out-cooldown too long | Lower the threshold; compare with the latency samples |
| `flapping: direction changed N times` | Thresholds too close or cooldowns too short | Widen the dead band; add the per-replica rate condition |
| `still at N replicas after the quiet phase` | The in-condition never becomes true | Print the latency and rate in the quiet phase and set the condition from them |
| Very high failure rate from the first second | Another stack answers on port 18000 | `netstat`/`ss` for 18000; stop it; `bash cleanup.sh` and set up again |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

Stops every process the lab started (including replicas your autoscaler added) and deletes `~/c16-lab20`. Nothing else was created.

## Stretch goals

1. Replace the latency rule with target tracking: `desired = ceil(current x avg_ms / target_ms)` with a target of 150 ms, and compare the replica sequence and failures.
2. Add scheduled scaling: raise the minimum to 4 for the first 30 seconds of the run (as if you knew the rush was coming) and compare the failure window with the reactive-only run.
3. Draw the cost of your run in replica-seconds (sum of replicas times duration from `autoscaler.log`) and compare with a fixed 6-replica design for the same 74 seconds.

*Verification status:* the scripted flow (setup, check before, solution, check after, cleanup) and a second, harder load profile were run on Windows Git Bash with CPython 3.13 on 2026-11-13; they were not run on Ubuntu 24.04. Lab ports collide with other C16 labs (see above).
