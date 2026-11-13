---
id: C16-L19
course: C16
module: C16-M6
title: "Observing cloud workloads"
level: intermediate
type: hands-on
estimated_minutes: 105
prerequisites: [C16-L12]
environment: local
cost: "Free"
tools: ["Bash, Python 3.9 or newer and curl (Linux, macOS or Windows Git Bash)", "jq (optional; a Python alternative is given everywhere)", "The standard-library stand-ins shipped with the lab (minicloud.py): a load balancer, two orders-api replicas, an inventory-api stub, a database node and an alert evaluator"]
diagrams: []
labs: [C16-LAB19]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Observing cloud workloads

## 1. Lesson introduction

At 14:05 on a busy Saturday, a Brewbase customer reports that placing an order shows an error. Nobody on the team knows whether this is one customer or all of them, whether it has been happening for five minutes or five hours, or whether the cause is the orders API, the inventory service behind it, the database or the network. The only evidence is the customer's screenshot.

A system you cannot observe is a system you can only guess about. In a cloud this is sharper than on a single back-office server: there is no console to look at, replicas come and go, and the machine that was serving the request may no longer exist when you investigate. **Observability** is the practice of making a running system explain itself: through numbers measured over time (**metrics**), through records of individual events (**logs**), and through the answer to "should traffic be sent here at all?" (**health checks**).

In this lesson you separate the kinds of signal (what the provider measures, what an agent measures, what your application reports, what the audit trail records), learn the two health endpoints every service should expose and who consumes them, and configure the three things Brewbase needs on day one: a readiness check wired into a load balancer, an alarm on the error rate, and a query over structured logs that finds a failing request. The lab runs these on a small offline stand-in for the Brewbase stack, so you need no account and no installation beyond Python.

**The problem this lesson solves:** when something goes wrong in a cloud workload, how do you learn about it quickly, decide whether traffic should still reach each replica, and find the one failing request among thousands?

## 2. Prerequisites

- C16-L12 completed: you deployed Brewbase web on a cloud VM and know the path from DNS to a running service, including a load balancer in front of replicas.
- Basic Bash, `curl` and reading JSON.
- Python 3.9 or newer for the lab. No cloud account is needed.

**Self-check.** Try these before reading on.

1. What does a load balancer do when a backend stops answering? (Answer: after a few failed probes it marks the backend unhealthy and stops sending it new requests.)
2. What is the difference between a process that is running and a service that works? (Answer: a process can be alive but unable to do its job, for example because it cannot reach its database.)
3. Why is a plain-text log line harder to search than a JSON log line? (Answer: you have to parse text with patterns that break when wording changes, whereas JSON fields can be filtered by name.)

## 3. Learning objectives

After this lesson you will be able to:

1. Distinguish provider metrics, guest metrics, application metrics, logs and audit logs, and name what each one answers.
2. Define health checks (liveness and readiness) and explain how load balancers and autoscalers use them.
3. Configure a basic metric alarm and a log query on a local Brewbase stack.

**How you will know:** in the lab, stopping `inventory-api` fires your alarm, no healthy `orders-api` replica leaves the load balancer rotation, and you can name the request identifier of one failing order from the JSON logs.

## 4. Conceptual explanation

### 4.1 Five kinds of signal, five questions

It helps to ask what question a signal answers before choosing it.

| Signal | Who produces it | Example for Brewbase | Question it answers |
|---|---|---|---|
| **Provider metrics** | The cloud platform, measured from outside the guest | VM CPU utilisation, network bytes, disk operations, load balancer request counts and 5xx counts | Is the infrastructure busy or failing? Collected with no setup, at a fixed interval |
| **Guest metrics** | An agent running inside the VM | Memory use, free disk space, process counts | What does the OS inside the VM see? The platform cannot see these from outside, so you need an agent |
| **Application metrics** | Your own code | `orders_api_requests_total` by status code, request duration, queue depth | Is the *service* working for users? Closest to what customers feel |
| **Logs** | Your code and the OS | One JSON line per request with status, duration, request id and any error | What exactly happened in this one request? |
| **Audit logs** | The cloud control plane | "Role X changed firewall rule Y at 14:02" | Who changed the infrastructure? (C16-L17) |

Two practical points. First, the provider's metrics are free of effort but **limited to what the hypervisor can see**: a VM can show 20 percent CPU while the application returns errors for every request. Second, the best alarm signal is usually an **application metric** that reflects user experience (error rate, latency) rather than an infrastructure cause (CPU), because causes are many and symptoms are few. Alarm on the symptom; use the other signals to find the cause.

### 4.2 Metrics: numbers over time

A **metric** is a measurement with a name, optional labels and a timestamp, sampled repeatedly. Three shapes cover most needs.

- A **counter** only goes up (requests served, errors returned). You rarely look at its value; you look at its **rate**, the increase per second over a window.
- A **gauge** moves up and down (requests currently in flight, queue length, memory used).
- A **histogram or summary** records distributions (request durations), which is how you get a 95th-percentile latency.

Brewbase's `orders-api` exposes metrics in a plain-text format popularised by Prometheus. In the lab you will see lines like these:

```text
# TYPE orders_api_requests_total counter
orders_api_requests_total{zone="A",code="200"} 12
orders_api_requests_total{zone="A",code="502"} 3
orders_api_request_seconds_sum{zone="A"} 1.9041
orders_api_request_seconds_count{zone="A"} 15
orders_api_inflight{zone="A"} 0
```

The name says what, the labels (`zone`, `code`) slice it, and the value is the current reading. The **error ratio** over a window is the increase in 5xx requests divided by the increase in all requests. The **average latency** is the increase in `_seconds_sum` divided by the increase in `_seconds_count`. Averages hide slow outliers, which is why production systems also track percentiles; the lab keeps to averages and ratios for clarity.

**Scraping versus pushing.** A scraper (Prometheus's model) calls each target's `/metrics` endpoint on an interval, while an agent can instead push measurements to a service. Cloud monitoring services support both. What matters for you is that the application exposes *current state* cheaply and something else stores the history.

### 4.3 Logs: one record per event

A **log** is a record of something that happened. The structure matters more than the volume. Compare:

```text
2026-11-13 14:05:21 ERROR failed to create order 7f3a for customer 41: inventory call failed
```

```json
{"ts": 1794578721.2, "level": "error", "service": "orders-api", "zone": "A", "method": "POST", "path": "/orders", "status": 502, "ms": 512.4, "request_id": "7f3a1c9e", "error": "inventory call failed: timed out"}
```

The second line is **structured**: every field has a name and a type, so a query can ask for `status == 502` or `ms > 500` without regular expressions, and a log service can index the fields. The `request_id` field is the key habit: the load balancer assigns (or the client sends) an identifier, every service passes it on and logs it, and then one customer complaint becomes one searchable id across all services (distributed tracing, covered later, formalises this).

**Levels** (debug, info, warning, error) let you filter by severity; production usually logs info and above, and turns debug on temporarily. **Never log secrets or personal data** (passwords, tokens, full card numbers); logs are copied, retained for months and read by many people (C16-L17).

### 4.4 Audit logs versus application logs

Application logs record what *your software* did. Audit logs (control plane) record what *people and automation did to your cloud*. They answer different questions and are kept apart: an application log will never tell you who opened a firewall port, and an audit log will never tell you why one order failed. C16-L17 covers audit logs; keep both in mind during an incident, because "the errors started at 14:02" often has the answer "a configuration change was made at 14:01".

### 4.5 Health checks: liveness and readiness

A **health check** is a small request that asks a service "are you okay?". Two different questions are worth separating, and Brewbase's `orders-api` exposes one endpoint for each.

- **Liveness** (`/healthz`): *is the process alive and not stuck?* If this fails, restarting the process is a reasonable reaction. It should be cheap and should depend on nothing else: if it checked the database, a database outage would make every replica look dead and trigger a restart storm that fixes nothing.
- **Readiness** (`/readyz`): *can this instance serve traffic right now?* If this fails, the instance should be **removed from rotation** (not restarted) until it is ready again. It checks what the instance needs to do its job: for `orders-api` that is the database connection, because without the database it can answer no order request.

**Who consumes them.** A **load balancer** probes a path on each backend every few seconds and sends traffic only to backends that pass; the parameters are the interval, the timeout, and the number of consecutive failures (the *unhealthy threshold*) and successes (the *healthy threshold*) before a backend changes state. An **autoscaler** or a managed instance group may use the same checks to decide when to replace an instance. A **container orchestrator** uses liveness to restart and readiness to remove from service (C17 onwards).

**Which path should the load balancer probe?** The readiness endpoint, because the load balancer's job is to avoid sending users to an instance that cannot serve them. Probing liveness keeps an instance in rotation while it returns errors to customers; the lab demonstrates this.

**A subtle design rule: do not fail readiness for a shared downstream dependency that every replica shares.** If `/readyz` failed whenever `inventory-api` was down, every replica would fail readiness at the same moment, the load balancer would have *no* healthy backend, and a partial failure (orders that need inventory fail) would become a total outage (even the menu page and the orders that could succeed would be refused). Readiness should check what *this instance* needs to be useful at all, and the application should degrade gracefully for the rest, for example by returning a clear error for the one operation that depends on inventory. The lab's incident shows exactly this: inventory-api stops, the alarm fires, and both replicas stay in rotation.

### 4.6 Alarms: threshold, duration and missing data

An **alarm** (or alert) watches a metric and changes state when a condition holds. Three settings decide whether it is useful or noisy.

- **Threshold:** the value that counts as bad ("error ratio at or above 10 percent").
- **Evaluation window and duration:** the period over which the metric is computed ("over the last 5 seconds") and how long the condition must hold before the alarm fires ("for 2 seconds"). A short window reacts fast and flaps on small blips; a long window is calm and slow. Choose by the cost of a late alert versus a false one.
- **Missing data:** what to do when **no data arrives at all**. This is the setting people forget. If an alarm on error ratio treats missing data as "fine" and the service crashes completely, there are no requests and no errors, the ratio is undefined, and the alarm stays green while customers see nothing. For a service that should always receive traffic, missing data should count as **breaching**; for a batch job that runs once a day, "not breaching" or "ignore" may be right. Providers expose this choice under different names (for example, CloudWatch's treat-missing-data options, and similar settings in Azure Monitor and Cloud Monitoring; check current documentation).

An alarm usually moves through states: **OK**, **PENDING** (condition true but not yet for long enough) and **FIRING** (condition true for the full duration), then **RESOLVED** when it clears. The lab's evaluator logs those transitions so you can watch them.

Good alerts share three qualities: they are **actionable** (a human can do something), **symptom-based** (users are affected or about to be) and **linked to a runbook** (what to check first). Alerts that fire often and need no action train people to ignore alerts, which is worse than having none.

### 4.7 Retention and the cost of ingestion

Observability data is not free. Logs, in particular, are billed in two ways on most platforms: **ingestion** (per gigabyte received) and **storage** (per gigabyte per month kept), and querying may be charged too. The volume is easy to estimate and is worth doing before you turn something on.

Estimate: `lines per request x average line size x requests per day x days kept`. For Brewbase's orders API at a steady 50 requests per second, one log line of 200 bytes per request:

```text
requests per day   = 50 x 86,400                  = 4,320,000
bytes per day      = 4,320,000 x 200               = 864,000,000 bytes, about 0.86 GB
kept for 30 days   = 0.864 GB x 30                 = about 25.9 GB
kept for 90 days   = 0.864 GB x 90                 = about 77.8 GB
```

Multiply the gigabytes by your provider's current per-gigabyte prices (check the provider's pricing page; this course does not quote them, because they change). The decisions that follow from the arithmetic: **sample or drop debug logs** in production, **keep hot searchable logs short** (days to weeks) and archive older data to cheap object storage, set a **retention period per log group** instead of "forever", and watch for runaway volume (a retry loop that logs on every attempt can multiply the bill). Metrics are usually cheaper per signal, but high-cardinality labels (a label with a unique value for every user) multiply the number of series and can be expensive.

### 4.8 Provider tools and names

Every provider offers a managed monitoring service that collects provider metrics automatically and lets you add your own: **Amazon CloudWatch** on AWS, **Azure Monitor** (with Application Insights and Log Analytics) on Azure, and **Cloud Monitoring and Cloud Logging** on Google Cloud. Names and packaging change, so treat this list as orientation and check current documentation. The open-source stack of Prometheus (metrics), Alertmanager (alert routing) and Grafana (dashboards), with a log store such as Loki or OpenSearch, is widely used inside Kubernetes and on VMs. This lesson teaches the concepts with the smallest possible tools; depth on all of this is in C25.

## 5. Architecture and working principles

### 5.1 The lab stack

The lab runs six small processes on your machine, each standing in for a Brewbase or cloud component.

```text
 client ──> load balancer :18000 ──probe /readyz──> api-1 :18001 ─┐
                                  └─probe /readyz─> api-2 :18002 ─┼──> db node :18101
                                                                  └──> inventory-api :18201
 alert evaluator ──scrapes /metrics of api-1 and api-2 every second
```

- **api-1 and api-2** model two `orders-api` replicas. They serve `/menu` and `/orders`, answer `/healthz` and `/readyz`, expose `/metrics`, and write one JSON log line per request.
- **The load balancer** health-checks each backend on a path from its configuration file and round-robins requests to the healthy ones. Its thresholds mirror real ones: three failed probes to mark a backend unhealthy, two good ones to bring it back.
- **The database node** is a stand-in key-value store. `/readyz` calls it; if it does not answer, readiness fails.
- **inventory-api** is a stub that `/orders` calls to reserve stock. If it is down, order requests return a 502 with an error message in the log, but `/readyz` stays true because the replica itself is fine.
- **The alert evaluator** scrapes the replicas' `/metrics`, computes the error ratio over a window and emits `PENDING`, `FIRING` and `RESOLVED` lines.

These are course-written stand-ins in plain Python; they behave like the real components in the ways that matter here (probing, thresholds, windows, missing data) but are not the Brewbase containers, not Prometheus and not a performance model.

### 5.2 The decisions you make in the lab

| Decision | Bad starter value | Good value | Why |
|---|---|---|---|
| Load balancer probe path | `/healthz` | `/readyz` | The balancer must stop sending users to a replica that cannot serve them |
| Alarm window and duration | 60 s window, 120 s for | 5 s window, 2 s for (lab scale) | The starter alarm can never fire within the incident; real values are minutes, not seconds |
| Alarm threshold | 1.0 (100 percent errors) | 0.1 (10 percent) | A 100 percent threshold fires only after a total outage |
| Missing data | ignore | breaching | Silence from a service that should always have traffic is a failure |
| `/readyz` dependencies | (fixed in code) | database only | Do not turn a partial failure into a total one |

Real values differ: production error-ratio alarms evaluate over several minutes with multiple periods to avoid flapping. The lab shrinks the timescale so that an incident fits in 30 seconds.

### 5.3 The incident, step by step

`incident.sh` sends 8 orders per second for 30 seconds and stops `inventory-api` at second 6.

1. **t = 0 to 6 s.** All orders succeed; the error ratio is zero; both replicas are ready.
2. **t = 6 s.** `inventory-api` stops. Each order now fails after its call to inventory times out or is refused, and `orders-api` returns 502 and logs `inventory call failed`.
3. **A few seconds later.** The scraper sees the 5xx counter rise. Within a 5-second window the ratio crosses 0.1: the alarm becomes `PENDING`, and after 2 seconds above the threshold, `FIRING`.
4. **Throughout.** The load balancer keeps probing `/readyz` on both replicas. The database is fine, so both stay ready and in rotation; the snapshot at second 15 shows two healthy backends. Nothing healthy was removed.
5. **t = 15 s.** `inventory-api` starts again. Orders succeed; the 5-second ratio falls below 0.1 and the alarm becomes `RESOLVED`.
6. **Afterwards.** You query the JSON logs for `status == 502` and take the `request_id` of one failure, the identifier you would give to the owner of inventory-api.

The expected alert events look like this (times and exact ratios vary between runs; this output was produced by running the lab on the author's machine):

```text
13:12:09 PENDING  orders_api_error_rate error_ratio=0.163 over 5s (13 of 80)
13:12:11 FIRING   orders_api_error_rate error_ratio=0.469 over 5s (30 of 64)
13:12:22 RESOLVED orders_api_error_rate error_ratio=0.079 over 5s (8 of 101)
```

The load generator's summary for that run was `{"total": 240, "failed": 86, "failed_pct": 35.83, ...}`: 8 per second for 30 seconds is 240 orders, and 86 of them (35.83 percent) failed while inventory was down.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named companies.

**The green dashboard.** A team watches CPU on its VM metrics and sees 15 percent all day. Customers report errors every afternoon. The cause is an application-level connection-pool limit that the VM's CPU never shows. Adding an application metric (errors by status code and request duration) makes the problem visible in minutes. Lesson: infrastructure metrics tell you about machines; only application metrics tell you about users.

**The restart storm.** A service's liveness check queries the database. When the database has a brief outage, every replica fails liveness at once, the orchestrator restarts them all, and the restarts open hundreds of new database connections, which prolongs the outage. Lesson: liveness checks must depend on nothing external; put dependency checks in readiness.

**The total outage from a partial failure.** A payment-provider call is part of every replica's readiness check. When the provider has a short outage, every replica reports not-ready, the load balancer has no healthy backend and the whole site, including the menu page, goes down. A design that only fails the *payment* operation and keeps the site up would have lost far fewer orders.

**The alarm that never fired.** A team alarms on "5xx count above 100 in 5 minutes". A deployment bug crashes every replica at start-up, so there are no requests at all and no 5xx. Missing data was set to "not breaching", so the alarm stayed OK for forty minutes. Lesson: set missing data to breaching for services that must always have traffic, and add a synthetic check that makes a request from outside every minute.

**The log bill.** A debug flag is left on in production, logging the full request body at 50 requests per second. Ingestion grows tenfold, and the monthly bill for the logging service exceeds the compute bill. Lesson: do the volume arithmetic in section 4.7 before enabling anything, set retention per log group, and review the top log producers monthly.

## 7. Technical demonstration

The commands are for Linux, macOS or Windows Git Bash with Python 3.9 or newer and `curl`; use `python` where `python3` is not your interpreter. The outputs below were produced by running the lab on the author's machine (Windows Git Bash, CPython 3.13); identifiers, timings and counters will differ on yours.

### 7.1 Start the stack and look at the three signals

```bash
bash setup.sh          # from the lab source folder; creates ~/c16-lab19 and starts six processes
for i in 1 2 3; do curl -s -X POST localhost:18000/orders -H 'Content-Type: application/json' -d '{"item":"latte"}'; echo; done
curl -s localhost:18001/healthz; echo
curl -s localhost:18001/readyz; echo
curl -s localhost:18001/metrics
```

```text
stack up: 6 processes
LAB19 ready in /home/you/c16-lab19 (load balancer http://127.0.0.1:18000, healthy backends: 2)
{"id": "9d3489c145", "status": "CONFIRMED"}
{"id": "9e0081ccde", "status": "CONFIRMED"}
{"id": "89f151a1b2", "status": "CONFIRMED"}
orders-api zone A ok
{"ready": true}
# TYPE orders_api_requests_total counter
orders_api_requests_total{zone="A",code="200"} 10
orders_api_requests_total{zone="A",code="201"} 1
orders_api_request_seconds_sum{zone="A"} 0.2959
orders_api_request_seconds_count{zone="A"} 11
orders_api_inflight{zone="A"} 0
```

Flags: `-s` silences curl's progress meter; `-X POST` and `-H`/`-d` send a JSON body. The `/metrics` output is a counter per status code plus a duration sum and count and an in-flight gauge. Note that the counts include the load balancer's own probe requests to `/healthz`: probes are traffic too, which matters when you compute rates.

The load balancer's view of its backends:

```bash
curl -s localhost:18000/lb/status
```

```text
{"backends": {"api-1": {"zone": "A", "healthy": true, "consecutive_ok": 9, "consecutive_bad": 0}, "api-2": {"zone": "A", "healthy": true, "consecutive_ok": 9, "consecutive_bad": 0}}, "window_s": 5, "rps": 0.6, "avg_ms": 191.2, "p95_ms": 253.1, "errors_5xx": 0, "requests": 3, "health": {"path": "/healthz", "interval_s": 0.5, "timeout_s": 0.4, "unhealthy_threshold": 3, "healthy_threshold": 2}}
```

Read the `health` block: the starter configuration probes `/healthz`, every 0.5 seconds, with a 0.4 second timeout, three failures to mark unhealthy and two successes to restore.

### 7.2 Why probing `/healthz` is the wrong choice

Make `api-1` unready without stopping it, using the flag file that the stand-in checks:

```bash
touch ~/c16-lab19/flags/api-1/not_ready
sleep 3
curl -s localhost:18000/lb/status | python3 -c 'import sys,json; print({k:v["healthy"] for k,v in json.load(sys.stdin)["backends"].items()})'
```

```text
{'api-1': True, 'api-2': True}
```

`api-1` now answers `/readyz` with 503, yet the load balancer still thinks it is healthy because it probes `/healthz`, which only says the process is alive. Customers routed to `api-1` would get errors from a replica that knows it cannot serve. Change the probe path in `~/c16-lab19/lb.json` from `"/healthz"` to `"/readyz"`; the load balancer re-reads the file every cycle (a real one applies the change through its API or console). Wait three seconds and look again:

```text
{'api-1': False, 'api-2': True}
```

Remove the flag (`rm ~/c16-lab19/flags/api-1/not_ready`) and, after two good probes, `api-1` returns:

```text
{'api-1': True, 'api-2': True}
```

### 7.3 A structured log line

```bash
head -2 ~/c16-lab19/logs/api-1.jsonl
```

```text
{"ts": 1794556880.364, "level": "info", "service": "orders-api", "zone": "A", "method": "GET", "path": "/healthz", "status": 200, "ms": 0.4, "request_id": "-"}
{"ts": 1794556880.891, "level": "info", "service": "orders-api", "zone": "A", "method": "GET", "path": "/healthz", "status": 200, "ms": 18.0, "request_id": "-"}
```

Each line is one JSON object (this format is called JSON Lines). The first lines are the load balancer's health probes, which carry no request id (`"-"`): a reminder to filter probe traffic out of your queries and dashboards.

### 7.4 Querying logs: with jq and without

With `jq` (a command-line JSON processor, optional):

```bash
jq -c 'select(.status == 502) | {ts, request_id, error}' ~/c16-lab19/logs/api-*.jsonl | head -3
```

`-c` prints compact one-line JSON, `select(...)` keeps records that match, and the object constructor `{ts, request_id, error}` picks fields. The same query in Python, needing no extra tool:

```bash
python3 - <<'PY'
import glob, json, os
for p in glob.glob(os.path.expanduser("~/c16-lab19/logs/api-*.jsonl")):
    for line in open(p):
        r = json.loads(line)
        if r["status"] == 502:
            print(r["ts"], r["request_id"], r.get("error"))
PY
```

After the incident of section 5.3, each matching line looks like `1794556921.3 c49ce13b inventory call failed: <urlopen error timed out>` (the error text depends on your operating system and Python version: a refused connection on some systems, a timeout on others, which is why you should key on the `status` field and not on message wording).

### 7.5 Common errors in this demonstration

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL ... did not open port 18001` during setup | Another program, or another lab's stack, already uses the port | `bash cleanup.sh`, stop the other program (the lab uses ports 18000, 18001, 18002, 18101, 18201) and retry |
| `healthy backends: 0` | Replicas still starting | Wait a few seconds; read `~/c16-lab19/logs/api-1.log` |
| `jq: command not found` | jq is not installed | Use the Python alternative above |
| Everything works but no `FIRING` appears | Alarm still has the starter values | Edit `rules.json` as in the lab, step 4 |

## 8. Hands-on lab

**Lab C16-LAB19: Health checks, a metric alarm and a log query for Brewbase** (about 60 minutes, `full` automation: runs offline with Bash, Python 3.9+ and curl).

1. `bash setup.sh` starts the stand-in stack: database node, inventory-api, two orders-api replicas, a health-checking load balancer on port 18000 and an alert evaluator.
2. Look at `/healthz`, `/readyz`, `/metrics` and the load balancer status. Make `api-1` unready and watch the balancer keep sending traffic while it probes `/healthz`; change the probe to `/readyz` and watch it react.
3. Edit `rules.json` so the alert fires at an error ratio of 10 percent over a 5 second window, held for 2 seconds, with missing data counted as breaching.
4. Run `bash incident.sh` to stop inventory-api under load; read the alert events and confirm both replicas stayed healthy in `lb_during.json`.
5. Query the JSON logs for a failing request and write its `request_id` into `failing_request.txt`.
6. `bash check.sh` (fails at the start, passes at the end); then `bash cleanup.sh`.

Full steps, expected output and cleanup are in `labs/LAB19_Health_Checks_A_Metric_Alarm_And_A_Log_Query_For_Brewbase/README.md`. The stack is made of course-written stand-ins in standard-library Python rather than the real Brewbase Compose stack and Prometheus; the concepts map one to one, and no account or secret is involved.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Load balancer probes a path that only says "process alive" | `/healthz` is the easy default | Probe the readiness path |
| Readiness depends on a dependency shared by all replicas | It feels safer to check everything | Check only what this instance needs; degrade gracefully for the rest |
| Liveness depends on the database | The check was copied from readiness | Make liveness dependency-free |
| Alarming on CPU only | CPU is easy to collect | Alarm on user-facing symptoms: error rate and latency |
| Missing data treated as OK | The default is often "ignore" or "not breaching" | Choose "breaching" for services that must always have traffic |
| Window and duration too long to catch short incidents, or too short to avoid flapping | Values copied from an example | Pick them from the cost of a late alert versus a false one; review after each incident |
| Logging plain text | It is the default of most libraries | Log JSON with a request id on every line |
| Logging secrets or full request bodies | Debugging convenience | Redact; log identifiers, not contents |
| Unlimited retention and debug logs in production | Nobody owns the bill | Estimate volume, set retention per group, review top producers |
| Probe traffic polluting rates and dashboards | Probes are real requests | Filter by path or user agent in queries |

## 10. Best practices

- **Expose two endpoints per service:** `/healthz` (liveness, dependency-free) and `/readyz` (readiness, checks what the instance itself needs).
- **Wire the load balancer to readiness,** with sensible thresholds (a few failures to remove, a couple of successes to return).
- **Instrument the application:** request counts by status code and request duration at minimum.
- **Alarm on symptoms and make them actionable;** each alert links to a runbook and has an owner.
- **Treat silence as a failure** for services that always receive traffic, and add an outside-in synthetic check.
- **Log structured JSON with a request id,** never secrets, with sensible levels.
- **Separate application logs from audit logs** and use both in an incident.
- **Do the volume arithmetic before enabling logging;** set retention per log group and archive cheaply.
- **Test the alarm** by causing the failure it is for (the lab does exactly this), not only by reading its definition.
- **Degrade gracefully:** a partial failure should be a partial outage.

## 11. Knowledge check

Answers are in `exercises/L19_answers.md`.

1. **Multiple choice.** Which signal can the cloud provider collect without any agent, from outside the VM? (a) Free disk space inside the guest. (b) Memory used by the application. (c) VM network traffic and CPU utilisation. (d) The error count of your own application.
2. **Multiple choice.** What should a load balancer's health probe use for `orders-api`? (a) `/healthz`, because it is fastest. (b) `/readyz`, because it reflects whether this replica can serve orders. (c) `/metrics`, because it has the most data. (d) `/`, because it is the home page.
3. **Conceptual.** Explain the difference between liveness and readiness, and what each one's failure should cause.
4. **Scenario.** `inventory-api` goes down. Replica readiness checks include a call to inventory-api. What happens to the site, and how would you redesign the readiness check and the orders operation?
5. **Scenario.** An alarm monitors "5xx responses above 50 per minute", with missing data treated as not breaching. A bad deployment makes every replica crash at start. What does the alarm do, and what would you change?
6. **Practical.** Write a `jq` command and the equivalent Python snippet that print the `request_id` of every log line in `orders.jsonl` where `status` is 500 or above.
7. **Calculation.** A service writes one 250-byte log line per request at 20 requests per second. How many gigabytes (decimal, 1 GB = 10^9 bytes) are produced per day, and how many are stored for 60 days? Show the steps.
8. **Conceptual.** Give two properties of a good alert and one thing that makes an alert harmful even if it is technically correct.

## 12. Practical assignment

**Assignment: a log report, and a proof that silence is detected.**

1. Run the lab incident (`bash incident.sh` after the solution steps, or your own run) so that `logs/api-1.jsonl` and `logs/api-2.jsonl` contain a failure period.
2. Write `log_report.py`, a standard-library Python script that reads one or more JSON-lines log files and prints, for every 10-second bucket, the number of requests, the number of 5xx responses, the error ratio and the 95th-percentile latency in milliseconds. It must **exclude the load balancer's health probes** (paths `/healthz` and `/readyz`), skip blank or half-written lines, and not depend on any error message text.
3. Run it on your incident logs and show in `report.md` that the bucket where `inventory-api` was down has a high error ratio and the buckets before and after do not.
4. Prove the missing-data rule. With the stack running, set `"missing_data": "notbreaching"` in `rules.json`, stop both replicas (`mc stack kill api-1 --dir ...`, same for `api-2`), wait 8 seconds and record the alert state; then set `"missing_data": "breaching"`, wait 6 seconds and record it again. Explain the difference in `report.md`.
5. Write `volume.md` with the log-volume arithmetic for the request rate and average line size you measured (bytes per line from `wc -c` divided by `wc -l`), at 30 and 90 days.

**Acceptance criteria (testable):**

- `log_report.py` runs on both files without error, excludes probe lines (the total of its request column equals the number of non-probe lines in the inputs) and prints one row per bucket.
- The report shows an error-ratio spike in at least one bucket and a near-zero ratio in the others.
- `report.md` shows the alert state as `OK` with `notbreaching` and `FIRING` with `breaching` after both replicas were stopped.
- `volume.md` shows each multiplication step and the final gigabyte figures.
- No script depends on the wording of an error message.

Hints are in `exercises/L19_hints.md`; the reference solution is in `exercises/L19_solution.md`.

## 13. Lesson summary

- Five signals answer five questions: provider metrics (infrastructure), guest metrics (the OS inside), application metrics (users), logs (individual events) and audit logs (changes to the cloud).
- Alarm on symptoms (error rate, latency) and use the other signals to find causes.
- Counters need rates; gauges move; averages hide outliers, so production also tracks percentiles.
- Liveness (`/healthz`) says the process is alive and should have no dependencies; readiness (`/readyz`) says this instance can serve and decides whether it stays in rotation.
- Load balancers probe readiness; do not fail readiness for a dependency every replica shares, or a partial failure becomes a total outage.
- Alarms have a threshold, a window and duration, and a missing-data rule; silence from a service that must have traffic is a breach.
- Log structured JSON with a request id; never log secrets.
- Logs cost money to ingest and keep; estimate the volume and set retention per log group.

## 14. Further learning

Optional. This lesson is complete without these.

- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the operational excellence and reliability pillars describe observability and alerting practices.
- [The Amazon Builders' Library](https://builder.aws.com/learn/topics/builders-library) (Amazon Web Services): first-hand articles on health checks, timeouts and operating distributed systems.
- [Cloud Native Glossary](https://glossary.cncf.io/) (CNCF): plain-language definitions of observability terms.
