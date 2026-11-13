---
id: C16-L23
course: C16
module: C16-M6
title: "Troubleshooting: the failover that did not happen"
level: intermediate
type: hands-on
estimated_minutes: 90
prerequisites: [C16-L21, C16-L19]
environment: local
cost: "Free"
tools: ["Bash (Linux, macOS, or Git Bash on Windows) and curl", "Python 3.9 or newer (standard library only; recorded with CPython 3.13.17)", "A text editor"]
diagrams: []
labs: [C16-LAB23]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Troubleshooting: the failover that did not happen

## 1. Lesson introduction

Brewbase now has two zones, a replica, and a design document that says it survives the loss of either zone. On a quiet Tuesday a power fault takes out zone A, and the design is tested for real. The dashboard shows two green tiles for zone B and a red one for zone A. The support inbox says otherwise: most customers see errors when they place an order and, for those who do get through, the order page says "not confirmed" for a few seconds after they pay. Ten minutes later it is still happening. The plan worked on paper. In production, the failover did not happen.

This is one of the most instructive failures in cloud operations, because every component is *working as configured*. The load balancer does exactly what its health check tells it to. The replica serves exactly the data it has. Nothing crashed; the system was simply configured to do the wrong thing at the moment it mattered, and nobody had ever made it fail on purpose to find out.

In this lesson you learn to read that kind of failure. You start from the symptom a customer reports, connect it to the three layers of a failover (detecting, routing, data), and find the specific misconfiguration in each layer: a health check on the wrong path, a threshold that makes detection slower than the outage, a DNS record that clients keep using, and a read that goes to a lagging replica. In the lab you receive a two-zone Brewbase with three such faults planted, reproduce the symptom, collect evidence, fix the faults one at a time, and write the incident note.

**The problem this lesson solves:** a redundant design can still fail if its failover path was never exercised; you need a method that starts from the symptom, finds the layer that failed, proves the cause with evidence and then proves the fix with a repeat of the failure.

## 2. Prerequisites

- C16-L21: the two-zone design, replicas, promotion, and detection time as probe interval times failures needed.
- C16-L19: the three signals (logs, metrics, health checks), liveness versus readiness, and how a log line and a metric are read.
- Bash, `curl`, and reading JSON. Python is used only inside the lab's stand-in programs and the checker.

**Self-check.** Try these before reading on.

1. A load balancer probes `/healthz` and `/readyz` returns 503 on one instance. Which one decides whether that instance receives traffic if the probe path is `/healthz`? (Answer: `/healthz`, so a 503 from `/readyz` has no effect on routing.)
2. A probe runs every 2 seconds and removes a backend after 5 failures. How long can a dead backend still receive traffic? (Answer: about 10 seconds: 2 x 5.)
3. Why can a read from a replica return older data than the write you just made? (Answer: asynchronous replication: the replica applies changes a short time after the primary acknowledges them.)

## 3. Learning objectives

After this lesson you will be able to:

1. Diagnose why a load balancer keeps sending traffic to a failed zone.
2. Diagnose stale reads caused by replica lag after failover.
3. Fix the health-check and failover configuration and document the evidence in an incident note.

**How you will know:** you can take the lab's broken environment, name all three faults from evidence (not guessing), explain why fixing only one or two leaves the symptom in place, repeat the zone-loss drill with fewer than 5 percent failed requests, and write an incident note another engineer could use.

## 4. Conceptual explanation

### 4.1 Start from the symptom, then name the layer

A failover is three things that must all work, in order:

| Layer | Question | If it fails, the symptom is |
|---|---|---|
| **Detect** | Does the system *notice* that a component is unusable? | Customers keep being sent to the failed component |
| **Route** | Once noticed, does traffic *move* to a healthy component, quickly and for every client? | Some clients recover, others keep failing (DNS caches, long-lived connections) |
| **Data** | Does the healthy component have the *right data* and can it write? | Errors on writes, or successful requests that show stale or missing data |

Start from what the customer sees, and ask which layer would produce exactly that:

| What is reported | Most likely layer | First thing to look at |
|---|---|---|
| "A steady share of requests fail, never recovering" | Detect: the failed backend is still in rotation | The load balancer's view of each backend and the probe it uses |
| "It failed for several minutes, then recovered by itself" | Detect: too slow, or Route: caches expiring | Probe interval times failures; DNS time-to-live (TTL) |
| "Some users are fine, others still fail" | Route: client caching, connection reuse, per-region differences | Which address each client resolves; whether connections are reused |
| "Orders succeed but show the wrong status" | Data: reads served from a lagging or stale replica | Which database the read went to; replica lag |
| "Writes fail after the switch" | Data: the new primary is read-only or the application still points at the old one | Role of the new primary; the application's connection setting |

This table is a map of hypotheses, not answers. You still prove each one with evidence.

### 4.2 Detect: the health check on the wrong path or port

A load balancer knows nothing about your application. It sends a small request (the **health check** or **probe**) to each backend on a path and port that you choose, and treats a successful reply as "healthy". So the load balancer's whole picture of reality is *whatever the probe proves*. Three common faults follow.

**The probe tests liveness, not readiness.** C16-L19 introduced the difference. A liveness endpoint (`/` or `/healthz`) answers "the process is running". A readiness endpoint (`/readyz`) answers "this instance can serve requests right now", for example because it can reach its database. If the load balancer probes the liveness path, an instance that is up but unable to serve (a database it cannot reach, a full queue, an impaired zone where the process still runs) looks perfectly healthy and keeps receiving customers. In the lab, `api-a` keeps answering `/` with 200 while every order request fails with 503, so a probe of `/` never removes it.

**The probe tests the wrong port or protocol.** Probing port 8080 when the service listens on 8000, or HTTPS when the backend speaks HTTP, makes *every* backend fail the probe: the balancer then has no healthy backends and may either return errors or, depending on the product, fail open and send traffic to all of them. Both are wrong. When you configure a probe, test it from the balancer's point of view, not from your laptop.

**The probe is too deep.** The opposite mistake: a readiness probe that checks every dependency. If `/readyz` fails whenever `inventory-api` is down, then when inventory fails every `orders-api` instance reports "not ready" at once and the balancer removes all of them. A partial failure (orders could still be taken, with a degraded stock check) turns into a total outage. Readiness should test what a request *cannot be served without*, not everything the application talks to. (C16-LAB19 shows the safe version.)

A good probe is shallow enough to avoid cascades, deep enough to catch the failures that matter, and cheap enough to run every few seconds.

### 4.3 Detect: thresholds and intervals against detection time

A probe is repeated, and a single failure is rarely enough to remove a backend, because one dropped packet should not take a server out of service. Three settings decide how a backend moves between states:

- **Interval:** how often the probe runs.
- **Unhealthy threshold:** how many consecutive failures remove the backend.
- **Healthy threshold:** how many consecutive successes bring it back.

The time from the failure to the removal is about `interval x unhealthy threshold` (plus up to one timeout per probe). Brewbase's lab starts with an interval of 1 second and a threshold of 20: **20 seconds** in which a failed zone keeps receiving half of the traffic. (The syllabus story says ten minutes; the lab scales the numbers down so that you can iterate, but the logic is identical: at 30 seconds and 20 failures, it would really be ten minutes.)

Choosing the values is a trade-off, not a rule:

| Setting | Too aggressive | Too lax |
|---|---|---|
| Short interval, low threshold | Healthy servers removed after a hiccup (flapping); more probe traffic | |
| Long interval, high threshold | | Failures take minutes to notice; customers see errors the whole time |

A common starting point is a detection time of a few seconds to tens of seconds, with a healthy threshold of at least 2 so that a recovering backend does not flap in and out. The number to write down, in the review and in the runbook, is **the detection time you actually get**, computed, not the two raw settings. A threshold of 20 looks like a minor detail; as a detection time it is the outage.

### 4.4 Route: DNS TTL and client caching

Not every failover goes through a load balancer. If you fail over a site by changing a DNS record (for example pointing `orders.example.com` at the recovery region), the time to recover has more parts:

```text
time to recover  ≈  detection  +  time to change the record  +  TTL  +  extra caching by clients
```

The **TTL** (time to live) is the number of seconds a resolver may cache an answer. If the record has a TTL of 300 seconds, then up to five minutes after you change it, some resolvers will still return the old address. Worse, some software caches DNS beyond the TTL (a long-lived process may resolve a name once at start, some runtimes and libraries hold an answer for a long time by default; check the configuration of yours), and **connection reuse** (keep-alive connections, connection pools) means that an established connection to the failed address is used until it breaks, with no new lookup at all.

So a DNS-based failover is slower and less predictable than a load-balancer failover, and the usual advice is: lower the TTL *before* you need it (a 300-second TTL cannot be shortened during an incident), keep long-lived clients able to re-resolve, and measure how long real clients take. Remember that the TTL is a request to caches, not an order.

### 4.5 Data: replica lag and read-after-write consistency

When the application reads from a replica, it reads the database as it was a moment ago. For most pages that does not matter. For the page a customer opens *immediately after* placing an order, it does: they wrote a new row and expect to read it back. The replica may not have it yet, or may show the earlier state (`PENDING` instead of `CONFIRMED`). The property the customer expects is **read-after-write consistency** ("read your own writes").

After a failover, lag also changes what you read. The replica you promote holds only what had replicated before the primary died; orders acknowledged in the last moments may be missing (that is the data-loss window of C16-L21, and the RPO of C16-L22).

The usual fixes, from simplest to most refined:

1. **Read from the primary** for flows that need freshness (order status right after payment), and from replicas for the rest (menu, history). Simple and correct; it loads the primary.
2. **Session or token consistency:** the write returns a position in the change log (in PostgreSQL, a log sequence number), and a later read waits until the replica has replayed at least that position, or goes to the primary if it has not.
3. **Synchronous replication**, which removes the lag at the cost of write latency (C16-L21).

There is a second, less obvious data fault: a **hidden dependency on the failed zone.** In the lab, order-status reads go to the replica, and the replica lives in zone A. When zone A dies, the reads do not merely return stale data: they fail, on both zones' application servers, because the read path depends on a database that is gone. A design that routes read traffic to "the replica" has made the replica's zone a single point of failure for reads.

### 4.6 Test the failover path, not just the happy path

Every fault above is invisible on a normal day: the probe path, the threshold, the TTL and the read routing all look fine until a component fails. The only way to find them is to **make the component fail on purpose** and watch what customers would see. The drill has four rules:

1. **Define pass before you start:** a target such as "fewer than 5 percent failed requests and no stale reads when one zone is lost".
2. **Generate realistic load during the failure.** A failover that works for one request tells you nothing about requests in flight.
3. **Record evidence** (the balancer's view of each backend during the failure, logs, metrics, the load result) so that a failed drill points to a cause.
4. **Repeat the drill after every fix** and after every change to the failover path. A fix you have not re-tested is a hypothesis.

A drill that fails is a success of the process: it found the fault on a Tuesday afternoon with the team watching, not at 08:40 on a Saturday.

## 5. Architecture and working principles

### 5.1 The environment in the lab

The lab uses the same small stand-in programs as C16-LAB21: a load balancer, an `orders-api` per zone, a replica database in zone A and the primary in zone B, and a load generator.

```text
 client ──> load balancer :18000 ──probe──> api-a (zone A) ──┐
                              └─probe──> api-b (zone B) ──┼──> primary db-b (zone B) ──replicates (lag 0.3 s)──> replica db-a (zone A)
                                                           └──> reads of order status: cluster.json "order_reads" = replica (the fault)
```

Three faults are planted: the probe path is `/`; the interval is 1 second with an unhealthy threshold of 20; order status reads go to the replica. During the drill, at t=8 seconds, zone A fails "grey": `api-a` keeps running, so `/` still answers 200, but every order request returns 503, and the replica `db-a` is killed. A grey failure is realistic: the process is alive while the thing it needs is not.

### 5.2 Where each fault leaves evidence

| Fault | Where the evidence is | What it shows |
|---|---|---|
| Probe path `/` | `lb_during.json` (the load balancer's status at t=20 s) | `api-a` is `healthy: true` with `consecutive_bad: 0` while failing |
| Probe path `/` | `curl localhost:18001/` and `curl localhost:18001/readyz` side by side | `/` says `ok`; `/readyz` says `{"ready": false, ...}` |
| Threshold 20 at 1 s | `lb.json` (`interval_s`, `unhealthy_threshold`) | Detection time 20 s; with the right path `consecutive_bad` is still climbing at t=20 s |
| Reads from the replica | `cluster.json` (`order_reads`), `logs/api-*.jsonl` | `GET /orders/<id>` lines with status 404 (`upstream 404`) right after the order was created; after the replica is lost, status 500 |
| Replica lag | `curl localhost:18102/status` | `"lag_s": 0.3` on the primary node |
| The result of the drill | `load.json`, `load.out` | `failed_pct`, `stale_reads`, `outage_window_s` |

### 5.3 The triage procedure

1. **Write the symptom in one sentence**, as the customer sees it, with numbers: "about 80 percent of requests fail from the moment zone A fails to the end of the test; successful orders read back stale".
2. **Name the layer** with the table in section 4.1 (detect, route, data).
3. **Gather the balancer's view** at the moment of failure (the one thing that tells you what it believed).
4. **Compare the probe with a real request.** Probe by hand the exact path the balancer uses, then make a real request. If they disagree, the probe is the fault.
5. **Compute the detection time** (interval x threshold) and compare it with the outage you observed.
6. **Check the data path:** which database does each read and each write use, and what is the lag?
7. **Fix one fault at a time**, repeat the drill after each, and write down what changed. Several faults can hide one another (section 7).
8. **Write the incident note:** symptom, cause (with evidence), fix, prevention.

### 5.4 Why the faults hide each other

If you repair only one fault, the symptom may barely move, which tempts you to conclude that the fix did nothing. In the lab, three effects overlap:

- With reads still on the replica, **every status read fails** after zone A is lost, on both zones' servers, regardless of what the load balancer does. Fixing the probe alone cannot help.
- With the probe still on `/`, **`api-a` stays in rotation** whatever the threshold. Fixing the threshold alone cannot help.
- With the threshold still at 20, even the right probe takes 20 seconds to act, so about half the traffic fails for those 20 seconds.

The numbers in section 7.4 show each of these. The lesson: after a fix that "did nothing", do not revert it; ask which remaining fault is now dominating.

## 6. Real-world engineering examples

These are illustrative scenarios, not accounts of any named company.

**The green dashboard.** A team's load balancer probes the home page. The home page is a cached static document that loads fine even when the application behind it is down. During an application outage, all instances stay "healthy" and customers see a working site that cannot take orders. A probe on a path that touches the application and its database fixes it.

**Detection longer than the outage.** A threshold of 10 failures at a 30-second interval means 5 minutes before a failed instance is removed. A rolling restart that causes 3 minutes of errors is over before the balancer ever reacts, and the team finds out by reading customer complaints. The review rule that followed: every health-check change must state the detection time.

**The DNS change that took half an hour.** A company fails over to its recovery region by editing a DNS record whose TTL is 1 hour. Most clients move within minutes, but a mobile app caches the address for the lifetime of the process, and a partner's integration caches for much longer. The fix is a short TTL set in advance, a documented client behaviour, and a load balancer or traffic-management layer in front instead of raw DNS changes.

**Stale order status.** After a database failover, shop staff see orders flicker between "pending" and "confirmed". The status page reads from a replica that lags the primary. Because the lag is usually a fraction of a second, nobody noticed before the failover; after it, the promoted replica was seconds behind. Reading order status from the primary, and keeping replicas for reporting, removed the symptom.

**The replica nobody thought to include.** A team removes the failed zone's web servers from rotation correctly, and the site still errors: the code reads user sessions from a cache node that lived in the failed zone, and the library retries for 30 seconds before giving up. The dependency was invisible in the architecture drawing and obvious in a drill.

## 7. Technical demonstration

Outputs below were produced by running the lab on the author's machine (Windows, Git Bash, CPython 3.13). The balancer and database ran on shifted local ports there because another exercise was using the default ones; the behaviour is the same. Your numbers will differ a little from run to run.

### 7.1 Reproduce the symptom

```bash
cd ~/c16-lab23
bash drill.sh
```

```text
waiting for both backends to be in rotation...
drill: 40 s at 8 orders/s; zone A fails at t=8 s
t=8s   zone A fails: api-a impaired, db-a lost
t=20s  load balancer snapshot saved to lb_during.json
load result: {"total": 320, "failed": 257, "stale_reads": 63, "failed_pct": 80.31, "first_bad_s": 0, "last_bad_s": 39, "outage_window_s": 40}
```

Two observations. **Failures last to the end of the test** (`last_bad_s: 39`): the balancer never reacted. And **`stale_reads: 63`** and `first_bad_s: 0`: before the failure, orders already read back stale. (In the lab, each order is a write followed by a read, and the balancer alternates requests, so the writes land on `api-b` and the reads on `api-a`; that is why the share of failures is higher than "half".)

### 7.2 What the balancer believed

```bash
python3 -c "import json; b=json.load(open('lb_during.json'))['backends']; print(b)"
curl -s localhost:18001/       # liveness path
curl -s localhost:18001/readyz # readiness path, while api-a is impaired
```

```text
{'api-a': {'zone': 'A', 'healthy': True, 'consecutive_ok': 29, 'consecutive_bad': 0}, 'api-b': {'zone': 'B', 'healthy': True, 'consecutive_ok': 29, 'consecutive_bad': 0}}
orders-api zone A ok
{"ready": false, "reason": "flag"}
```

This is the first fault shown in one screen. At t=20 s, twelve seconds after zone A failed, the balancer considered `api-a` healthy with 29 consecutive successes, and a human with `curl` can see that `/` says `ok` while `/readyz` says not ready. (`"reason": "flag"` is how the lab marks the injected impairment; in the real world the reason would be a failed dependency.) The balancer was asking the wrong question.

### 7.3 The configuration, read as arithmetic

```bash
cat lb.json
cat cluster.json
python3 detect.py
```

```text
{"backends": [...], "health": {"path": "/", "interval_s": 1.0, "timeout_s": 0.4, "unhealthy_threshold": 20, "healthy_threshold": 2}}
{"primary": "http://127.0.0.1:18102", "replica": "http://127.0.0.1:18101", "order_reads": "replica"}
broken lab config : 20.0 s
fixed lab config  : 1.5 s
30 s x 20 failures: 600.0 s = 10.0 minutes
DNS failover worst case: 450.0 s = 7.5 minutes
```

`detect.py` is five lines: `detection = interval x threshold`. It shows that the lab's 20 seconds is the same mistake as a 10-minute outage at production settings (30 seconds x 20 failures), and that a DNS failover with a 90-second detection, a 300-second TTL and 60 seconds of over-caching in clients takes up to 450 seconds (7.5 minutes). `order_reads` is `replica`: the third fault.

### 7.4 Fix one thing at a time, and repeat the drill

After each change, `bash drill.sh` again. This is one real sequence, with the result of each drill:

| Change | failed_pct | stale_reads | outage_window_s | What it tells you |
|---|---|---|---|---|
| None (broken start) | 80.31 | 63 | 40 | Baseline: three faults |
| `order_reads` to `primary` | 80.00 | 0 | 32 | Stale reads gone; failures unchanged: `api-a` is still in rotation |
| Probe path to `/readyz` | 48.44 | 0 | 20 | `api-a` is removed, but only after 20 s; at t=20 s `lb_during.json` still shows it healthy with `consecutive_bad` of 13, below the threshold of 20 |
| Interval 0.5 s, threshold 3 | 3.44 | 0 | 2 | Detection in 1.5 s; the remaining failures are those in flight before it |

(The first and last rows come from separate runs on one machine; the middle rows are one run each. Run-to-run variation is a few percentage points.)

Two instructive variations, from the same session: with the path and threshold fixed but reads left on the replica, `failed_pct` stayed at **79.69** with 65 stale reads, because every read went to the lost replica; with reads and threshold fixed but the path left at `/`, it also stayed at **79.69**, because `api-a` was never removed. Each fault alone is enough to keep the symptom, which is why the first fix seems to do nothing.

### 7.5 The incident note

```text
# Incident note: zone A failure did not fail over

## Symptom
During the zone-loss drill about 80 percent of requests failed for the rest of the test, and the orders that did
succeed read back as not confirmed.

## Cause
Three faults. (1) The health check probed "/" (liveness), which still answered 200 on the impaired api-a, so api-a
was never taken out of rotation (evidence: lb_during.json showed api-a healthy with consecutive_bad 0 while /readyz
returned 503). (2) The unhealthy threshold was 20 at a 1-second interval: a 20-second detection time. (3) orders-api
read order status from the replica, which lags the primary by 0.3 s and, after the failure, was in the lost zone.

## Fix
Probe /readyz, interval 0.5 s, threshold 3 (1.5 s); order_reads set to primary. Drill repeated: 3.4 percent failed,
0 stale reads.

## Prevention
Run the zone-loss drill in the release pipeline and fail the build above 5 percent failed requests. Review rule:
every health-check change states the detection time. Read-after-write paths read from the primary.
```

The `solution.sh` of the lab writes a longer version of the same note.

## 8. Hands-on lab

**Lab C16-LAB23: Repair a two-zone Brewbase that fails to fail over** (about 90 minutes, `full` automation, broken start, free, no cloud account).

Deviations from the syllabus, stated honestly: the stand-in programs of `files/minicloud.py` replace Compose containers (needs only Python 3.9 and Bash); timings are scaled down (the syllabus symptom says ten minutes, the drill takes 40 seconds); and zone A fails "grey" (its process keeps running while requests fail and its database replica is lost). The syllabus names three faults: a probe of `/` instead of `/readyz`, an unhealthy threshold of 20 checks, and reads from a lagging replica; all three are planted as described.

`setup.sh` starts the broken environment; `check.sh` fails at that point. You then:

1. Reproduce the symptom with `bash drill.sh`.
2. Gather evidence for each fault (`lb_during.json`, `curl` of `/` and `/readyz`, `lb.json`, `cluster.json`, the logs).
3. Fix one fault at a time, repeating the drill, and record the result of each.
4. Write `incident.md` with Symptom, Cause, Fix and Prevention (at least 120 words, naming `readyz`, `threshold` and `replica`).
5. Run `bash check.sh`: it passes when the probe is `/readyz`, the detection time is 5 seconds or less, reads go to the primary, a fresh drill has fewer than 5 percent failed requests and no stale reads, `api-a` was out of rotation at t=20 s, and the note is complete.

I ran `setup.sh`, `check.sh` (failing at the start), `solution.sh`, `check.sh` (passing) and `cleanup.sh` on Windows (Git Bash, CPython 3.13); I have not run them on Ubuntu 24.04. Full instructions are in `labs/LAB23_Repair_A_Two_Zone_Brewbase_That_Fails_To_Fail_Over/README.md`.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Health check on `/` or the home page | It is the easiest path to configure | Probe a readiness endpoint that checks what a request needs |
| Health check on the wrong port or protocol | A copied configuration | Test the probe from the balancer's side; look at the balancer's own view of each backend |
| Readiness that checks every dependency | It feels thorough | Check only what a request cannot be served without; degrade gracefully for the rest (C16-L21) |
| An unhealthy threshold set without computing the detection time | Two settings look harmless | Write interval x threshold next to the setting and compare it with the outage you can tolerate |
| A healthy threshold of 1 | Quick recovery looks attractive | Use at least 2 so a recovering backend does not flap |
| A long DNS TTL on a failover record | The default was never reviewed | Lower the TTL in advance, not during the incident; test how clients behave |
| Assuming clients re-resolve | Library or runtime caches | Measure with real clients; restart long-lived processes if needed |
| Reads from a replica in the flow right after a write | The code path was written for scale, not for consistency | Read from the primary for read-after-write flows, or use a consistency token |
| A hidden dependency on the failed zone | A cache, replica or service lives there | Draw the data path, not just the web path; drill the loss of each zone |
| Fixing one fault, seeing no change and reverting | Another fault dominates | Keep the fix, record the result, and ask what is dominating now |
| Declaring victory without repeating the drill | The fix "obviously" works | Repeat the failure, with load, and compare with the target |
| Skipping the incident note | The fix feels like the end | Write it while evidence is fresh: symptom, cause with evidence, fix, prevention |

**On Windows with Git Bash:** a command-line argument that starts with `/` (such as a probe path `/readyz`) may be rewritten by the shell into a Windows path such as `C:/Program Files/Git/readyz` when it is passed to a Windows program. If your configuration contains such a path, the balancer's view will show it and every backend will be unhealthy. Edit the JSON in a text editor, or set `MSYS_NO_PATHCONV=1` for that one command.

## 10. Best practices

- **Probe readiness, not liveness,** and keep the check shallow enough to avoid a cascade.
- **Compute and record the detection time** of every health check; set it from the outage you can tolerate.
- **Use a healthy threshold of at least 2** to avoid flapping.
- **Keep DNS TTLs short on records you may need to fail over,** and set them before the incident.
- **Route reads deliberately:** the primary for read-after-write, replicas for the rest; draw where each read goes.
- **Remove hidden dependencies on a single zone,** including caches, replicas and shared services.
- **Drill the failover with load,** define the pass criteria first, and repeat after every change to the failover path.
- **Fix one fault at a time** and record the effect of each fix.
- **Write the incident note with the evidence,** and turn each prevention item into a ticket, a test or a review rule.
- **Put the drill in the pipeline** so that a change that breaks failover fails the build.

## 11. Knowledge check

Answers are in `exercises/L23_answers.md`.

1. **Multiple choice.** The load balancer probes `/` every 1 second and removes a backend after 20 failures. An instance is impaired: `/` returns 200, but every order request returns 503. What does the balancer do? (a) Removes it after 1 second. (b) Removes it after 20 seconds. (c) Never removes it. (d) Removes it after the first 503 order request.
2. **Calculation.** A probe runs every 15 seconds and a backend is removed after 4 consecutive failures. How long can a failed backend receive traffic, to the nearest second? Propose settings that give 6 seconds or less and name one risk.
3. **Conceptual.** Explain the difference between a liveness check and a readiness check, and say which one a load balancer should probe and why.
4. **Scenario.** After a zone failure, half the customers see errors for 8 minutes and then everything recovers by itself. The probe is `/readyz`, the interval 30 seconds and the unhealthy threshold 16. Explain the 8 minutes with arithmetic and name the fix.
5. **Scenario.** Failover is done by changing a DNS record with a TTL of 600 seconds. Detection takes 45 seconds. What is the worst-case time until all well-behaved resolvers use the new address? Name two ways clients could take longer.
6. **Scenario.** Customers pay for an order and the next page says "pending" for a second, then "confirmed" after a refresh. Name the likely cause, one evidence source, and two possible fixes.
7. **Conceptual.** Why can a status read from a replica fail entirely (not just return stale data) after a zone failure? What kind of fault is this?
8. **Practical.** You change the health-check path and the symptom (80 percent of requests failing) does not change. Give two reasons it might not have changed, and say what you would check next.
9. **Practical.** Write the four headings of an incident note and, for each, one sentence of what belongs under it for the Brewbase lab.

## 12. Practical assignment

**Assignment: review three health checks, price a DNS failover, and write a prevention rule.**

Three load balancers front three Brewbase services. Their health checks are:

| Service | Path | Interval | Timeout | Unhealthy threshold | Healthy threshold |
|---|---|---|---|---|---|
| `web` | `/` | 30 s | 5 s | 3 | 1 |
| `orders-api` | `/readyz` | 5 s | 2 s | 2 | 3 |
| `inventory-api` | `/readyz` | 10 s | 5 s | 10 | 10 |

`/readyz` of `orders-api` checks its database and `inventory-api`; `/readyz` of `inventory-api` checks only its own database. The `web` service is a static site served from files.

1. For each service compute the detection time (interval x unhealthy threshold) and the time for a recovered backend to rejoin (interval x healthy threshold). Use a short Python script and include it.
2. Review each configuration: list at least one problem for each of the three, say what symptom it would produce, and give the changed values. Argue about `orders-api`'s `/readyz` checking `inventory-api`: what happens when inventory fails, and what do you change?
3. A DNS failover record for `orders.example.com` has a TTL of 300 seconds. A health check with an interval of 30 seconds and a threshold of 3 detects the failure. Clients may cache for up to 60 seconds longer than the TTL. Compute the worst-case time to recover. Propose a change that cuts it below 2 minutes and name one cost of your change.
4. Write a one-paragraph **prevention rule** (a rule a review or a pipeline could check) that would have caught the lab's three faults.

**Acceptance criteria (testable):**

- The script runs and prints the six numbers (three detection times and three rejoin times), and the document quotes them.
- Each of the three reviews names a specific problem with a specific setting, and the proposed values produce a detection time you compute.
- The `orders-api` readiness argument identifies the cascade (all instances removed when inventory fails) and proposes a fix.
- The DNS worst-case time is computed with the formula in section 4.4, with every term named.
- The prevention rule is checkable (a number or a condition, not "be careful").

Hints are in `exercises/L23_hints.md`; the reference solution is in `exercises/L23_solution.md`.

## 13. Lesson summary

- A failover has three layers: detect the failure, route traffic away from it, and serve correct data from the survivor. Start from the symptom and ask which layer produces it.
- A load balancer believes only what its probe proves. A probe of a liveness path (`/`) keeps an impaired instance in rotation; probe readiness, but not so deeply that a dependency failure removes everything.
- Detection time is interval times unhealthy threshold. A threshold that looks like a detail can be the whole outage; write the computed time next to the setting.
- DNS failover adds TTL and client caching to detection; lower TTLs before you need them and measure real clients.
- Replica reads are stale by the replication lag; read-after-write flows should read from the primary or use a consistency token. A read path that points at a replica in the failed zone is a hidden dependency.
- Faults hide each other: after a fix that seems to do nothing, ask which fault now dominates.
- The only way to find these faults is to fail a zone on purpose, with load, and repeat the drill after every fix.
- Close with an incident note: symptom, cause with evidence, fix, prevention.

## 14. Further learning

Optional. This lesson is complete without these.

- [Cloudflare Learning Center](https://www.cloudflare.com/learning/) (Cloudflare): vendor-neutral explanations of DNS, TTL, caching and load balancing (vendor content; the concepts are general).
- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the reliability pillar on health checks, failover and testing recovery.
- [Google Cloud Architecture Center](https://docs.cloud.google.com/architecture) (Google Cloud): reference architectures and reliability guidance for multi-zone workloads.
