---
id: C16-L20
course: C16
module: C16-M6
title: "Scalability and elasticity"
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C16-L19, C16-L06]
environment: local
cost: "Free"
tools: ["Bash, Python 3.9 or newer and curl (Linux, macOS or Windows Git Bash)", "The standard-library stand-ins shipped with the lab (minicloud.py): orders-api replicas, a load balancer and a load generator", "A text editor"]
diagrams: [C16-D15]
labs: [C16-LAB20]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Scalability and elasticity

## 1. Lesson introduction

Brewbase announces a "free pastry with every large latte" promotion at 08:00 every Friday. For weeks the orders API runs comfortably on two replicas. On the first Friday, within five minutes, orders arrive at several times the usual rate, every replica is busy, requests queue behind each other, response times climb from a tenth of a second to several seconds, and customers start to see errors. An hour later the rush is over and the system is idle again. The team now has two bad choices: run six replicas all week "just in case", paying for idle machines, or stay with two and lose orders every Friday.

The cloud offers a third choice: add replicas when load arrives and remove them when it leaves. That property is **elasticity**, and the ability to handle more load by adding capacity is **scalability**. They are related but not the same thing, and neither is automatic: an application that keeps customer sessions in its own memory cannot simply be cloned, a policy with the wrong thresholds flaps between sizes, and a new replica that needs thirty seconds to start does not help in the first thirty seconds of a spike.

In this lesson you compare vertical and horizontal scaling and find the state that blocks the second; choose between scaling policies (target tracking, step, scheduled, queue-based); learn why warm-up, cooldown and minimum capacity exist; and then **build a small autoscaler yourself** that grows and shrinks a set of Brewbase `orders-api` replicas from a latency metric. Writing the loop once, however small, is the best way to understand what the cloud's managed autoscaling services are doing for you.

**The problem this lesson solves:** how to give Brewbase enough capacity during a rush and not pay for it during the quiet hours, without the system oscillating or dropping orders while it adjusts.

## 2. Prerequisites

- C16-L19 completed: you can read health checks, metrics and alarms; the autoscaler in this lesson is a control loop built on the same signals.
- C16-L06 completed: you know how cloud VMs are grouped, imaged and replaced, which is the unit an autoscaler adds and removes.
- Bash, Python 3.9 or newer and curl for the lab. No cloud account is needed.

**Self-check.** Try these before reading on.

1. What does a load balancer need to know about a new backend before sending it traffic? (Answer: that it is ready; it probes the readiness endpoint until enough probes pass.)
2. Why can a service that stores a customer's shopping basket in its own memory not run on several replicas behind a round-robin load balancer? (Answer: the next request may reach a replica that has never seen that customer.)
3. What is the difference between a metric's average and its 95th percentile? (Answer: the average can hide a slow tail; the 95th percentile is the value that 95 percent of requests beat.)

## 3. Learning objectives

After this lesson you will be able to:

1. Compare vertical and horizontal scaling and identify state that blocks horizontal scaling.
2. Choose between target-tracking, step, scheduled and queue-based scaling for a given load pattern.
3. Build a small autoscaler script that adds and removes Brewbase API replicas from a metric.
4. Explain warm-up, cooldown and minimum capacity and their effect on cost and latency.

**How you will know:** in the lab, your autoscaler keeps replicas between 2 and 6, follows a three-phase load without flapping, loses almost no requests, and you can explain which managed cloud service replaces your script and what that service does that yours does not.

## 4. Conceptual explanation

### 4.1 Scalability and elasticity

**Scalability** is the ability of a system to handle more load by adding resources. **Elasticity** is the ability to add *and remove* resources automatically as load changes, so that capacity follows demand. A system can be scalable but not elastic (you can add servers, by hand, over weeks) and a bit of elasticity without much scalability (an autoscaler that can add replicas of a design that stops getting faster at ten replicas because they all wait for one database).

Why it matters in cloud terms: you pay for what runs. Capacity sized for the peak wastes money the rest of the day; capacity sized for the average fails at the peak. Elasticity is how a cloud turns a variable workload into a variable bill instead of a constant one, provided the application can use it.

### 4.2 Vertical and horizontal scaling

**Vertical scaling** (scaling up) gives one instance more resources: a larger VM size with more CPU and memory. **Horizontal scaling** (scaling out) runs more instances of the same thing and spreads the work between them.

| | Vertical (scale up) | Horizontal (scale out) |
|---|---|---|
| How | Stop or resize the instance to a bigger size | Add replicas behind a load balancer |
| Application change needed | Usually none | The application must be stateless or share its state |
| Downtime | Often a restart is needed (varies by provider and size) | None; new replicas join while others serve |
| Upper limit | The largest instance size available | Many instances, limited by the shared parts (database, queue) |
| Failure impact | One big instance is a single point of failure | Losing one of many replicas is a small loss |
| Cost shape | Larger sizes can cost more than proportionally at the top end (check price lists) | Roughly linear in the number of replicas |

Rule of thumb for Brewbase: scale the **stateless tiers** (web, orders-api, inventory-api, workers) horizontally, and scale the **database** vertically first (a bigger instance, read replicas for reads), because databases are the part with the hardest state. The database is also usually the true limit of how far horizontal scaling of the tiers above it can go.

### 4.3 Stateless services and the state that blocks scaling

A **stateless** service keeps nothing between requests that another replica would need. Anything a request needs comes in with the request or is fetched from a shared store. Then any replica can handle any request, and replicas can be added or removed freely.

State that blocks horizontal scaling, and where it should go:

| Hidden state | Symptom when you add replicas | Where to put it instead |
|---|---|---|
| Session data in process memory | Customers are "logged out" at random as requests hit different replicas | A shared session store (a cache such as Redis) or signed tokens held by the client |
| Files uploaded to the local disk | An uploaded image is missing when another replica serves the page | Object storage (C16-L13) |
| In-memory cache that must be consistent | Replicas disagree about a price or stock level | A shared cache, or accept short, bounded staleness deliberately |
| A scheduled job inside the app | It runs once per replica, so five replicas run it five times | A single scheduled task or a queue consumer designed for it |
| Local counters or locks | Rate limits and locks are wrong | A shared store or the database |
| Long-lived in-process connections or uploads | Scale-in drops them | Graceful draining (section 4.7) and resumable clients |

**Sticky sessions** (the load balancer sends one customer to one replica) are a workaround, not a fix: they keep the problem hidden until that replica is removed or fails, and they make scale-in disruptive and load uneven. Prefer externalising the state.

Brewbase's `orders-api` is designed stateless: the order lives in the database, the queue carries the work and the logs go to stdout (C16-L19). That is why it can be scaled out in the lab.

### 4.4 Scaling policies

An **autoscaling policy** says how to turn a metric into a replica count. Four types cover most needs; managed services provide all of them with different names (AWS EC2 Auto Scaling and Application Auto Scaling, Azure Virtual Machine Scale Sets autoscale rules, Google Cloud managed instance group autoscaler; check current documentation for exact features and limits).

**Target tracking.** You pick a metric and a target ("keep average CPU near 50 percent" or "keep average latency near 150 ms"), and the service adjusts the count to keep the metric near the target. The usual rule is proportional:

```text
desired replicas = ceil( current replicas x (current metric / target metric) )
```

With 4 replicas at 80 percent CPU against a target of 50 percent: `ceil(4 x 80/50) = ceil(6.4) = 7`. The Kubernetes horizontal pod autoscaler uses this formula; cloud target-tracking services behave similarly in spirit but add their own smoothing, so do not assume identical results. Target tracking is the best default: you state the goal, not the steps.

**Step scaling.** You define bands: "if latency is above 200 ms add 1 replica; above 800 ms add 2". Bigger breaches get bigger responses. It gives you explicit control and is easy to reason about; it needs more tuning than target tracking.

**Scheduled scaling.** You change the minimum or desired capacity at known times: "Friday 07:45, minimum 4". It is the right tool for **predictable** peaks (the Friday promotion), because capacity is ready before the load arrives and warm-up is no longer a problem. It does nothing for unpredictable ones.

**Predictive scaling.** The service forecasts load from history (daily and weekly patterns) and schedules capacity ahead of it. It suits regular patterns with enough history; check each provider's current offering and requirements.

**Queue-based scaling** deserves its own section.

### 4.5 Queue-based load levelling

Not all work has to finish while the customer waits. If `orders-api` puts a message on a queue and the Brewbase `worker` processes it, then a burst of orders lengthens the queue instead of overwhelming the workers. The queue **levels** the load: the arrival rate may spike, but the processing rate stays steady and the backlog drains later. Scaling then follows the queue, not the web tier:

```text
workers needed = arrival rate / rate one worker handles
backlog drain time = backlog / (workers x rate per worker - arrival rate)     (only if the denominator is positive)
```

Example: orders arrive at 40 messages per second and one worker handles 5 per second. You need at least `40 / 5 = 8` workers just to stand still. With 10 workers the processing rate is 50 per second, so a backlog of 1,200 messages drains at `50 - 40 = 10` per second, which takes `1,200 / 10 = 120` seconds. Scale on **queue depth** (or on "age of the oldest message") rather than CPU, because CPU can be low while the queue grows. In Brewbase the queue is RabbitMQ in the Compose stack (the container courses) and a managed queue service in a cloud design.

Queues also protect the database: workers consume at a rate the database can sustain, however spiky the web traffic. The price is that the customer's order is accepted but not yet processed, so the user interface must say "received", not "done", and the system must handle retries and duplicates (idempotent processing).

### 4.6 Warm-up, cooldown, minimum and maximum capacity

Four settings shape every autoscaler.

- **Minimum capacity** is the floor. It guarantees you can serve the baseline and survive losing one replica (for Brewbase, two replicas minimum, in separate zones later in C16-L21). Setting minimum to zero saves money but makes the first request after quiet pay a start-up delay.
- **Maximum capacity** is the ceiling. It caps cost when a bug or an attack produces endless load, and it protects shared dependencies (a database that tops out at a number of connections) from being overwhelmed by too many replicas.
- **Warm-up** is the time a new instance needs before it is useful: boot, start the application, pass health checks, fill caches. During warm-up it should not be counted in the metric, or the autoscaler will think capacity arrived when it has not. In managed services this appears as an instance warm-up setting; the load balancer's healthy threshold is the same idea in our lab.
- **Cooldown** is a pause after a scaling action before another may start, so that the system can settle and the metric can reflect the change. Without cooldown the loop sees the same overload on its next look, and adds again before the first new replica is useful: overshoot, followed by scale-in, then overshoot again.

Related: **hysteresis**. Use a **scale-out threshold higher than the scale-in threshold** (the lab uses 200 ms out, 160 ms in) so that a metric hovering around one value does not make the loop add and remove replicas in turn. The gap is the dead band in which the loop does nothing.

Figure C16-D15 shows the whole loop.

```mermaid
%% C16-D15 Autoscaling control loop
%% Used in: C16-L20. Alt text: A control loop. A metric such as latency or CPU is read from the running replicas; the policy compares it to a target and computes a desired replica count; the count is clamped between minimum and maximum capacity; a cooldown check decides whether the change may happen yet; the scaler then adds or removes replicas; new replicas pass a warm-up before they count as ready, and the metric is read again, closing the loop.
flowchart TD
    M["1. Read the metric<br/>latency, CPU, queue depth"] --> P["2. Policy compares metric<br/>with the target"]
    P --> C["3. Desired count<br/>clamped to min and max"]
    C --> K{"4. Cooldown over<br/>since the last change?"}
    K -->|"no"| W["Do nothing, wait one interval"]
    K -->|"yes, count differs"| S["5. Add or remove replicas"]
    K -->|"yes, count same"| W
    S --> U["6. Warm-up<br/>new replicas not counted<br/>until they are ready"]
    U --> M
    W --> M
```

*Figure C16-D15. Autoscaling control loop.*

1. The loop reads a metric from the running replicas (here the load balancer's average latency).
2. The policy compares it with its target or thresholds.
3. The desired count is clamped between minimum and maximum capacity.
4. A cooldown check blocks a change that comes too soon after the last one.
5. If the count differs and cooldown has passed, replicas are added or removed (removal drains traffic first).
6. New replicas warm up and pass readiness before they count; the loop reads the metric again.

Alt text: a control loop that reads a metric, compares it with a target, clamps the desired count between minimum and maximum, checks the cooldown, adds or removes replicas, waits for warm-up and reads the metric again.

### 4.7 Scale-in is the dangerous direction

Adding a replica is safe: it joins, passes readiness and takes traffic. Removing one can drop work. A safe scale-in has three steps, in this order, and the lab's autoscaler follows them:

1. **Stop sending new requests** to the replica (remove it from the load balancer or let it fail readiness).
2. **Let in-flight requests finish** (connection draining; managed services call this a deregistration delay, connection draining or a termination lifecycle hook, check current names).
3. **Stop the instance.**

If you stop the process first, every request it was serving fails. Also decide *which* replica to remove (the oldest, the newest, one in the busiest zone) because managed services have termination policies for exactly this.

### 4.8 Over- and under-provisioning: the cost arithmetic

**Under-provisioning** means too little capacity: latency rises, requests time out or fail, customers leave. Its cost is lost orders and lost trust. **Over-provisioning** means paying for capacity that sits idle. Its cost is a bill. Elasticity attacks both, but only if the policy is tuned.

An illustrative comparison. Suppose Brewbase needs 6 replicas for 2 hours a day (the rush) and 2 replicas for the other 22 hours. Count **replica-hours** per day:

```text
fixed at peak size   : 6 replicas x 24 h            = 144 replica-hours
elastic (ideal)      : 2 x 22 h + 6 x 2 h = 44 + 12 = 56 replica-hours
saving               : 144 - 56 = 88 replica-hours  (about 61 percent)
```

If one replica-hour cost 0.05 in some currency (an invented number for illustration; real prices depend on provider, region, size and purchase option, so check the pricing page), the fixed design costs `144 x 0.05 = 7.20` per day and the elastic one `56 x 0.05 = 2.80`. The elastic figure is an ideal: real autoscaling adds replicas a little late and removes them a little late (cooldown, warm-up), so the true saving is smaller, and the cost of a *mis-tuned* loop can be larger than fixed capacity if it oscillates. Costs and pricing options are covered in C16-L24; for now remember that **elasticity changes the shape of the bill, not only its size**.

Under-provisioning has a cost that does not appear on the bill. If a failure during the rush loses even a handful of orders at an average order value, you can compare that with the cost of keeping a higher minimum capacity during the promotion hour (scheduled scaling) and decide on facts.

### 4.9 Load generation for testing

You cannot trust a scaling policy you have not tested under load. A **load generator** produces requests at a chosen rate and shape (steady, ramp, spike) and records latency and errors. Use realistic mixes (reads and writes), a profile that includes a quiet period at the end (to test scale-in), and a limit that protects shared dependencies. Real tools include `hey`, `wrk`, `k6` and Locust (check each project's current status); the lab ships a small generator so that nothing needs installing. Performance and load testing in depth is C22; here you need only the idea that **the load profile is part of the test**, and that scale-in is as important to test as scale-out.

## 5. Architecture and working principles

### 5.1 The lab stack

```text
 load generator ──> load balancer :18000 ──> api-1 :18001 ─┐
                       ▲   (reads lb.json)  api-2 :18002 ─┼──> db node :18101
                       │                    api-3.. :1800n ┘
 autoscaler.py ────────┘  reads /lb/status (avg latency), starts/stops replicas, rewrites lb.json
```

- Two `orders-api` replicas start behind a load balancer on port 18000. Each replica is deliberately small: it handles one request at a time (`--capacity 1`) and each request takes about 100 ms of simulated work, so a replica can serve roughly ten requests per second and a second concurrent request waits.
- The load balancer exposes `/lb/status`, including `avg_ms` (average latency over its last 5 seconds) and `requests` (the number of requests in that window).
- **Your autoscaler** is a Python loop. Every 2 seconds it reads `/lb/status`, calls your `decide()` function with the current count, the latency and the time of the last change, and, if the answer differs, starts or stops replicas and rewrites `lb.json`. The load balancer rereads that file, probes new replicas for readiness (that is the warm-up) and then sends them traffic.
- The load generator runs a three-phase profile: **8 s at 3 orders per second, 14 s at 9, 26 s at 14, then 26 s at 3** (592 orders in total, about 74 seconds).

These are course-written stand-ins in standard-library Python. The replicas are local processes, not Compose containers or VMs; the control loop you write has the same structure as a real one, but real replicas take longer to start and real latency is noisier. The lab shrinks the timescales so that the full cycle fits in about a minute.

### 5.2 What the baseline looks like

Before writing any policy, run the load with the **starter** autoscaler, whose `decide()` always returns "no change". On the author's machine (Windows Git Bash, CPython 3.13) the result was:

```text
load result: {"total": 592, "failed": 284, "stale_reads": 0, "failed_pct": 47.97, "first_bad_s": 26, "last_bad_s": 49, "outage_window_s": 24}
```

Almost half the orders failed, in a 24-second window that starts when the 14-per-second phase overloads two replicas (each handles about ten per second). The autoscaler's samples showed the average latency climbing from about 120 ms to about 3,000 ms. This baseline is your evidence that scaling is needed, and the number you must beat.

### 5.3 A policy that works, and why each part is there

The reference policy, written for the lab, has these rules:

| Rule | Value | Why |
|---|---|---|
| Scale out by one when average latency is above | 200 ms | Baseline is about 120 ms; 200 ms means queuing has begun |
| Scale out by two when above | 800 ms | A step policy: a large breach needs a large response |
| Scale in by one when latency is below | 160 ms **and** the per-replica request rate is below 4 per second | Latency is low right after a scale-out because of the new capacity; the rate check proves load actually fell, and avoids removing what was just added |
| Cooldown after a change before scaling out again | 5 s | Long enough for new replicas to pass probes (warm-up) |
| Cooldown before scaling in | 6 s | Slightly longer: removing capacity is riskier than adding it |
| Minimum and maximum | 2 and 6 | Floor for availability; ceiling for cost |

Notice the **asymmetry**: scale out fast, scale in slowly and carefully. Over-reacting upwards costs a little money; over-reacting downwards costs orders.

The sequence from the author's run with the reference policy:

```text
scaled 2 -> 3 (avg 262 ms over 77 requests)
scaled 3 -> 4 (avg 216 ms over 111 requests)
scaled 4 -> 3 (avg 127 ms over 57 requests)
scaled 3 -> 2 (avg 118 ms over 31 requests)
load result: {"total": 592, "failed": 0, "stale_reads": 0, "failed_pct": 0.0, ...}
```

Replicas followed the load profile up to four and back to two, direction changed once (up, then down), and no order failed. Your numbers will differ run to run, because load timing and scheduling vary.

### 5.4 What the managed service does that the script does not

| Concern | Your script | A managed autoscaler (ASG, VM scale set, managed instance group) |
|---|---|---|
| Replacing unhealthy instances | No | Yes, from health checks |
| Spreading across zones | No | Yes, balances across zones |
| Image and launch configuration | Local processes | Launch templates, images and bootstrapping (C16-L05) |
| Warm-up | The load balancer's probes | Explicit instance warm-up setting |
| Draining on scale-in | A fixed 1.5 s sleep | Connection draining and lifecycle hooks |
| Termination choice | Newest-numbered replica | Configurable termination policies |
| Multiple policy types | One hand-written rule | Target tracking, step, scheduled, predictive |
| Safety limits and history | A log file | Cooldowns, activity history, notifications |
| Your effort | A loop you maintain | Configuration you review |

The lesson of the lab is not to run your own autoscaler in production; it is to know **what you are configuring** when you set a target and a cooldown in a managed one.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named companies.

**Flapping.** A team scales out above 70 percent CPU and in below 65. A load that hovers at 68 percent oscillates: the extra replica pulls the average to 60, which triggers scale-in, which pushes it back to 70. Every cycle starts and stops instances and drops some connections. Widening the dead band (out above 70, in below 40) and adding a cooldown stopped it.

**The session that vanished.** A team enables autoscaling and customers begin reporting random logouts. Sessions were stored in process memory; a new replica did not have them, and scale-in destroyed them. Sticky sessions hid the problem until the first scale-in. Moving sessions to a shared cache fixed it. Lesson: statelessness is a precondition for elasticity, not an optimisation.

**The cold spike.** A flash sale starts at noon and traffic goes from baseline to ten times baseline in one minute. Target tracking adds replicas, but each needs ninety seconds to boot and warm its cache, so the first two minutes are bad. A scheduled increase of the minimum at 11:50 solved it. Lesson: autoscaling reacts; for known peaks, schedule capacity ahead.

**The scale that moved the bottleneck.** An API scales from 4 to 40 replicas under load, and then the database runs out of connections and everything fails faster. The ceiling on replicas should have been set from the database's connection limit, and a connection pooler placed between them. Lesson: scaling one tier moves the bottleneck to the next shared resource; set maximum capacity from what the whole path can carry.

**The queue that smoothed Friday.** Moving order confirmation emails and stock reservations from the request path to a queue let Brewbase serve the Friday spike with the same web replicas: the queue grew for ten minutes and drained over the next twenty by scaling workers on queue age. Customers saw "order received" instantly. Lesson: decide what must be synchronous and what can wait.

## 7. Technical demonstration

All commands are for Linux, macOS or Windows Git Bash with Python 3.9 or newer and curl (use `python` where `python3` is not your interpreter). Outputs were produced by running the lab on the author's machine (Windows Git Bash, CPython 3.13); yours will differ in timing and counts.

### 7.1 The arithmetic first

Three calculations from section 4, checked with Python:

```bash
python3 -c "
import math
print('target tracking:', math.ceil(4 * 80 / 50))
print('workers needed :', 40 / 5)
print('drain seconds  :', 1200 / (10 * 5 - 40))
"
```

```text
target tracking: 7
workers needed : 8.0
drain seconds  : 120.0
```

`math.ceil` rounds up, because you cannot run 6.4 replicas. The last line is the backlog divided by the surplus processing rate (50 per second capacity minus 40 per second arrivals).

### 7.2 Start the stack and look at the metric your loop will read

```bash
bash setup.sh            # from the lab source folder
curl -s localhost:18000/lb/status
```

```text
LAB20 ready in /home/you/c16-lab20: 2 replicas behind http://127.0.0.1:18000 (healthy: 2). Edit /home/you/c16-lab20/autoscaler.py, then run: bash run_test.sh
{"backends": {"api-1": {...}, "api-2": {...}}, "window_s": 5, "rps": ..., "avg_ms": ..., "p95_ms": ..., "errors_5xx": 0, "requests": ..., "health": {...}}
```

The two fields your loop uses are `avg_ms` (average latency over the last 5 seconds, 0.0 if there were no requests) and `requests` (how many requests fell in that window). Everything else (percentiles, per-backend health) is there for you to explore.

### 7.3 The shape of the starter

`autoscaler.py` in your lab folder is mostly finished. The part you write is one function and four numbers:

```python
MIN_REPLICAS = 2
MAX_REPLICAS = 6
INTERVAL_S = 2            # how often the loop looks at the metric
SCALE_OUT_MS = None       # TODO: average latency (ms) above which you add a replica
SCALE_IN_MS = None        # TODO: average latency (ms) below which you remove a replica
COOLDOWN_OUT_S = None     # TODO: minimum seconds between a change and the next scale-out
COOLDOWN_IN_S = None      # TODO: minimum seconds between a change and the next scale-in

def decide(current, avg_ms, requests, now, last_change):
    """Return the desired number of replicas."""
    return current  # TODO
```

The loop calls `decide()` every two seconds, clamps the answer to the minimum and maximum, then adds or removes replicas one at a time. Adding starts a new local process and appends it to `lb.json`; removing takes it out of `lb.json` first, waits 1.5 seconds for in-flight requests and then stops it (the three scale-in steps of section 4.7). Every change and every sample is appended to `autoscaler.log` as a JSON line.

### 7.4 Measure the baseline

Do this once before you write any policy, so you know what you are improving on:

```bash
cd ~/c16-lab20
bash run_test.sh
```

`run_test.sh` starts your autoscaler in the background, runs the load profile (about 70 seconds), stops the autoscaler and prints its decisions and the load generator's result. With the starter (no policy) the expected result is heavy failure:

```text
autoscaler decisions:
load result: {"total": 592, "failed": 284, "stale_reads": 0, "failed_pct": 47.97, "first_bad_s": 26, "last_bad_s": 49, "outage_window_s": 24}
```

There are no decisions to print, because the starter never scales. Fields of the load result: `total` orders sent, `failed` orders that did not complete, `failed_pct` the percentage, and `first_bad_s`/`last_bad_s` the first and last second in which an order failed.

### 7.5 Read your own log

```bash
python3 -c "
import json
for l in open('autoscaler.log'):
    e = json.loads(l)
    if e['event'] == 'scale':
        print(e)
"
```

Each `scale` event has `from`, `to`, `avg_ms` and `requests`, the metric values that triggered it. To plot or inspect the samples, filter on `'event' == 'sample'` and look at `replicas` and `avg_ms` over time: you should see latency rise, replicas follow, and latency fall.

### 7.6 Common errors in this demonstration

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL ... did not open port 1800x` | A previous run is still alive, or another program uses the port | `bash cleanup.sh`, then retry; ports 18000, 18001, 18002, 18101 and the ports of added replicas (18003 and up) are used |
| The count goes to 6 and stays there | The scale-in rule never becomes true (thresholds too low, or no idle-rate check) | Print `avg_ms` and the per-replica rate in the quiet phase and set the scale-in condition from those values |
| The count flaps up and down | The scale-in threshold is too close to the scale-out threshold, or the cooldowns are too short | Widen the dead band; lengthen the cooldown |
| Many failed requests although you scaled | Scale-out is too slow (cooldown too long or threshold too high), or scale-in removed replicas under load | Compare the timestamps of `scale` events with `first_bad_s`; shorten scale-out cooldown, lengthen scale-in |
| `loop error: ...` lines | A transient failure reading `/lb/status` | The loop continues; investigate only if it repeats |

## 8. Hands-on lab

**Lab C16-LAB20: Build a tiny autoscaler for orders-api** (about 90 minutes, `full` automation: runs offline with Bash, Python 3.9+ and curl).

1. `bash setup.sh` starts the database node, two `orders-api` replicas and the load balancer, and places `autoscaler.py` (the starter) in `~/c16-lab20`.
2. Run `bash run_test.sh` once with the starter to record the no-scaling baseline.
3. Implement `decide()` and choose the numbers: scale out above a latency threshold, scale in below a lower one, respect the cooldowns, stay between 2 and 6 replicas.
4. Run `bash run_test.sh` again; read `autoscaler.log`. Iterate until the replica count follows the load without flapping and fewer than 5 percent of orders fail.
5. Write `explanation.txt` (at least 30 words) naming the managed cloud service that replaces your script in AWS, Azure or Google Cloud and what it does that your script does not.
6. `bash check.sh` (fails before step 4, passes after); then `bash cleanup.sh`.

Full steps, expected output and cleanup are in `labs/LAB20_Build_A_Tiny_Autoscaler_For_Orders_API/README.md`. The replicas are local processes started by a standard-library Python stand-in, not Compose containers, and the lab needs no account and no secret.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Scaling a service that keeps state in memory | The app worked on one instance | Externalise sessions, files and counters first |
| Using sticky sessions to avoid fixing state | It is the fastest workaround | Use it only as a bridge; plan to remove it |
| Same threshold for scale-out and scale-in | It looks symmetrical | Leave a dead band; make scale-in slower than scale-out |
| No cooldown, or one shorter than warm-up | The loop sees the same overload again before new capacity helps | Cooldown at least as long as warm-up |
| Scaling on CPU for a latency problem (or the reverse) | CPU is the default metric | Scale on the metric that reflects the bottleneck: latency, queue depth, concurrency |
| Removing a replica before draining it | Stop-then-remove feels natural | Remove from the load balancer, drain, then stop |
| No maximum capacity | "Unlimited" sounds safe | Set a ceiling from cost and from shared limits such as database connections |
| Minimum of one replica | Saves money | Keep at least two (in separate zones) for availability |
| Autoscaling with no load test | The policy looks right on paper | Test scale-out and scale-in with a realistic profile |
| Scaling the web tier while the database is the bottleneck | The database does not scale like the tier above it | Find the true bottleneck; consider queues, caches and read replicas |

## 10. Best practices

- **Design stateless first;** autoscaling is the reward, not the starting point.
- **Prefer target tracking** as the default policy, add step policies for large breaches, and use scheduled scaling for known peaks.
- **Scale on the metric that matches the bottleneck:** latency or concurrency for request services, queue depth or age for workers.
- **Scale out fast, scale in slowly:** a short scale-out cooldown, a longer scale-in cooldown, and a dead band between thresholds.
- **Include warm-up in the design:** count new instances only when they are ready.
- **Drain before you stop** on every scale-in.
- **Set sensible minimum and maximum capacity:** minimum for availability, maximum for cost and for the limits of shared dependencies.
- **Load test both directions,** including a quiet phase at the end.
- **Review the activity history regularly** for flapping, hitting the ceiling or sitting at the floor, and adjust.
- **Use queues for work that can wait,** and scale workers on queue depth.

## 11. Knowledge check

Answers are in `exercises/L20_answers.md`.

1. **Multiple choice.** Which is the clearest sign that an application is not ready for horizontal scaling? (a) It logs to standard output. (b) Customers are randomly logged out when a second replica is added. (c) It exposes a `/healthz` endpoint. (d) It runs in a container.
2. **Multiple choice.** Which policy type is best for a promotion that always starts at 08:00 on Fridays? (a) Target tracking only. (b) Scheduled scaling. (c) Vertical scaling after the rush. (d) No scaling; use a bigger database.
3. **Calculation.** A service has 5 replicas at 90 percent average CPU. The target is 60 percent. Using the proportional rule, how many replicas does target tracking want? Show the steps.
4. **Calculation.** Orders arrive at 60 messages per second and each worker handles 4 per second. (a) How many workers are needed to keep up? (b) With 18 workers and a backlog of 900 messages, how long does the backlog take to drain?
5. **Conceptual.** Explain warm-up and cooldown and say what goes wrong if the cooldown is shorter than the warm-up.
6. **Scenario.** An autoscaler scales out above 70 percent and in below 65 percent, and its replica count oscillates every two minutes. Diagnose and propose two changes.
7. **Scenario.** Scale-in drops customers' in-progress checkouts. Describe a safe scale-in sequence that prevents it.
8. **Conceptual.** Name three things a managed autoscaling service does that a simple script like yours does not, and the cloud service name for one provider.

## 12. Practical assignment

**Assignment: tune your autoscaler against a harder load profile and justify every number.**

1. Complete the lab so that your autoscaler passes `check.sh`.
2. Create a second load profile that is harder than the lab's: for example `6:3,6:16,20:6,30:16,30:3` (seconds at orders per second; the lab's own is `8:3,14:9,26:14,26:3`). Run it with your autoscaler by copying `run_test.sh`, changing the `--profile` argument of the load command, and recording the result as `load2.json`.
3. Produce `tuning.md` with: your five numbers (scale-out threshold, scale-in threshold, both cooldowns, idle-rate or equivalent), the reason for each one tied to measurements (the baseline latency, the failed percentage with no autoscaling, the time a new replica takes to be ready), the replica sequence for both profiles, the failed percentage for both, and one experiment where you changed a single number and describe the effect.
4. Write a one-paragraph note on what would change if the minimum were 1, and what would change if the maximum were 10 with a database that allows 20 connections and each replica opens 4.

**Acceptance criteria (testable):**

- `check.sh` passes for the lab profile.
- For the harder profile, the replica count stays between 2 and 6, direction changes are justified (at most one up-down cycle per load rise and fall), and fewer than 15 percent of orders fail (the starting spike is steep and a new replica needs a few seconds to be ready, so some loss is expected).
- `tuning.md` ties each number to a measurement and includes the single-change experiment with before and after results.
- The note on minimum and maximum capacity computes the connection limit correctly (a maximum of 10 replicas at 4 connections each needs 40 connections, which exceeds the limit of 20, so the maximum must not exceed 5).
- No secrets or real credentials appear in any file.

Hints are in `exercises/L20_hints.md`; the reference solution is in `exercises/L20_solution.md`.

## 13. Lesson summary

- Scalability is handling more load by adding resources; elasticity adds and removes them automatically, so the bill follows demand.
- Vertical scaling makes one instance bigger; horizontal scaling adds replicas and needs stateless services or shared state.
- State that blocks scale-out: sessions in memory, local files, per-process caches, jobs inside the app. Externalise it; sticky sessions are a workaround.
- Policies: target tracking (state a goal; `ceil(current x metric / target)`), step (bands), scheduled (known peaks), predictive (forecasts), and queue-based scaling on backlog.
- Queues level load; scale workers on queue depth or age, and size them from arrival rate over worker rate.
- Minimum capacity protects availability, maximum protects cost and shared limits, warm-up is the time before an instance counts, and cooldown stops the loop from reacting twice to the same event; keep a dead band between out and in thresholds.
- Scale out fast, scale in slowly, and drain before stopping.
- Test the policy with a load profile that includes the quiet phase.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Amazon Builders' Library](https://builder.aws.com/learn/topics/builders-library) (Amazon Web Services): articles on load shedding, timeouts and operating at scale.
- [The System Design Primer](https://github.com/donnemartin/system-design-primer) (Donne Martin, community): scalability, load balancing, caching and asynchronism in one place.
- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the performance efficiency and cost optimisation pillars discuss right-sizing and elasticity.
