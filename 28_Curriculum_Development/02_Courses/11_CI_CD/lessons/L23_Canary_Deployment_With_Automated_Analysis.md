---
id: C11-L23
course: C11
module: C11-M7
title: Canary deployment with automated analysis
level: advanced
type: hands-on
estimated_minutes: 210
prerequisites: [C11-L22]
environment: local-containers
cost: "Free. Docker Engine with Compose v2, public images (NGINX, Prometheus, k6), no accounts."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine with the Compose v2 plugin", "NGINX (container)", "Prometheus (container)", "k6 (container)", "curl", "Python 3"]
diagrams: [C11-D13]
labs: [C11-LAB23]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Canary deployment with automated analysis

## 1. Lesson introduction

Blue-green (C11-L22) tests the new version before any customer reaches it, but only with the traffic you thought to invent. The smoke test creates an order for a test customer; real customers order with odd quantities, old browsers, flaky networks and an inventory service that is slow on Monday mornings. Some problems appear only under real traffic, and by the time you see them in a blue-green release, everybody is on the new version.

A **canary release** takes the opposite risk trade. It lets a *small* share of real customers use the new version first, watches how it behaves compared with the old one, and widens the share only while the evidence stays good. If the evidence turns bad, only a few customers were affected, and the pipeline sends them back automatically. The name comes from the canary taken into a mine to warn miners of bad air before it harmed them.

Doing this by hand (watching a dashboard and typing a command) fails in the usual ways: people look at the wrong graph, get distracted, or hesitate. So the lesson's central skill is making the *decision* automatic: a script asks the metrics system a precise question after each step and acts on the answer.

There is a limit that few tutorials mention. A canary that gets five percent of a small service's traffic may see only a handful of requests in the time you are willing to wait, and a handful of requests cannot tell a healthy version from a broken one. You will compute how many are needed and learn how to compensate.

**The problem this lesson solves:** exposing a new version gradually to real traffic, deciding from measurements and not from hope, and aborting automatically, while being honest about what a small sample can and cannot show.

## 2. Prerequisites

- C11-L22 (blue-green): the state, the atomic switch, the gate and verify-from-outside habits carry over directly.
- C11-L21: readiness, draining, and expand and contract migrations. Canary has the same two-versions-at-once data requirement as rolling updates.
- **Refresher: Prometheus.** C25-L03 and C25-L04 teach Prometheus scraping and PromQL properly. Section 4.3 gives enough to read the lab's queries; the lab provides a configured Prometheus and the queries.

**Self-check:**

1. What does a counter metric do over time, and why do you query it with `rate()` or `increase()`? (It only goes up; `rate` and `increase` turn it into a per-second rate or a count over a window.)
2. What is a p95 latency? (The value below which 95 percent of requests fall.)
3. Why must the schema suit both versions during a canary? (Both serve real requests against one database at the same time.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Implement weighted traffic splitting between stable and canary versions at the proxy.
2. Define canary success criteria from error rate and latency and query them from Prometheus.
3. Automate progressive steps with analysis between them, aborting and rolling back on failure.
4. Explain the statistical limits of canary analysis at low traffic and how to compensate.

## 4. Conceptual explanation

### 4.1 What a canary is, and how it differs from its neighbours

A canary release runs two versions side by side, **stable** and **canary**, and controls the **weight** (share of requests) each receives. A rolling update also runs two versions, but its proportions follow the number of replicas and nobody decides them from evidence. Blue-green runs two versions but never sends them real traffic at the same time. Canary is the only strategy of the three whose *purpose* is to compare the versions under real load.

| | Blue-green | Canary | Feature flag |
|---|---|---|---|
| What is split | Environments, then everything switches | Requests between two running versions | Behaviour inside one version |
| Who sees the new thing first | Nobody (synthetic tests only) | A small share of real users | Chosen users or a percentage |
| What you learn before full exposure | Does it start, do smoke paths work | How it behaves under real traffic | How the feature behaves for those users |
| Rollback | Switch back | Set weight to zero | Turn the flag off |
| Cost | A second full environment | Small extra capacity | None |
| Best for | Fast, all-at-once releases with an instant way back | Risky changes in services with enough traffic | Separating deploy from release; long-running experiments |

They combine. A common pattern is: blue-green in staging, canary in production, and a flag around the riskiest behaviour inside the release so that a bad behaviour can be switched off without a new deployment at all. Which one to use is the question "what failure am I afraid of, and what is the cheapest way to find out first?"

### 4.2 Weighted traffic splitting at the proxy

The simplest weighted split is two servers in an NGINX `upstream` with weights:

```nginx
upstream orders {
    server stable:3000 weight=95;
    server canary:3000 weight=5;
    keepalive 16;
}
```

NGINX distributes requests in proportion to the weights (a weighted round-robin), so about one request in twenty reaches the canary. The same file written with a script and applied with `nginx -t && nginx -s reload` is the control surface for the pipeline: step 25 percent is just new weights 75 and 25. Two special cases: weight 0 for the canary means leaving it out of the upstream entirely, and 100 percent means leaving *stable* out. (Marking a server `down` would also work, but then its name must still resolve at reload.) HAProxy does the same with `weight` on `server` lines, and cloud load balancers have weighted target groups.

Some things to know about proportional splits:

- **The split is per request, not per user.** One customer may get the old version on one request and the new on the next, which can show them odd behaviour (a feature appears and disappears, a page loads from two versions). If the user journey needs consistency, route by something stable about the user instead: a hash of a cookie, the client address, or a header (`hash $cookie_session consistent;` in the upstream, or `ip_hash`). The cost is that proportions become approximate, and sticky routing by client address makes all users behind one corporate gateway land on the same version.
- **Several NGINX worker processes each keep their own rotation**, so a short run of requests may not match the weights exactly; over hundreds of requests it does.
- **Canary traffic is not representative if only some users reach it** (sticky by cookie means only returning users; a canary limited to internal staff tests different behaviour from customers).
- **Both versions need the same inputs.** A cache in front of them, a shared queue, the same database: see C11-L21 section 4.6.

On Kubernetes the proportions can follow replica counts, but exact percentages need a service mesh or an ingress/gateway that supports weights, which is what Argo Rollouts drives (C15-L31).

### 4.3 Refresher: reading the metrics

The lab's application exposes metrics at `/metrics` in the Prometheus text format. Prometheus **scrapes** (fetches) that page every few seconds and stores each value with a timestamp. Two kinds of metrics matter here.

A **counter** only ever goes up. `http_requests_total{path="/orders",code="500"}` counts the requests answered with 500 since the process started. The raw number is rarely interesting; what matters is how fast it grows. `rate(x[30s])` is the per-second average increase over the last 30 seconds, and `increase(x[30s])` is the total increase over the window. Both handle a counter that resets to zero when a process restarts.

A **histogram** records durations in buckets: `http_request_duration_seconds_bucket{le="0.1"}` counts requests that took at most 0.1 seconds (the cumulative total, so each bucket includes the ones below it). From buckets you can compute an approximate percentile:

```promql
histogram_quantile(0.95, sum by (le) (rate(http_request_duration_seconds_bucket{track="canary"}[30s])))
```

Read it from the inside out: take the per-second rate of each bucket over the last 30 seconds, add them up across instances while keeping the `le` label, and ask for the value that 95 percent of requests are faster than. Two cautions. Percentiles from histograms are **interpolated inside a bucket**, so they are only as precise as the bucket boundaries (the lab's slow build, with every request between 0.5 and 1.0 seconds, shows a p95 near 0.975 s, not exactly 0.8 s). And dropping the `le` label in `sum` breaks the calculation.

**Labels are everything.** Prometheus adds labels from its scrape configuration; the lab sets `job="orders-api"` and `track="stable"` or `"canary"`, so queries can separate the two versions. A selector that names a label value that does not exist matches **nothing**, and `sum()` of nothing is an empty result, not zero. That one fact causes the most embarrassing canary failures (C11-L24) and is why the analysis script treats "no data" as failure.

### 4.4 Success criteria: what to measure and how to judge

A canary needs **criteria written before the release**, from a small set of signals:

- **Error ratio**: 5xx responses divided by all responses, for the canary. This is the signal almost everyone starts with, and it catches crashes, bad configuration and broken dependencies.
- **Latency**: the p95 (or p99) of request duration. It catches slowness that produces no errors, such as the lab's slow-inventory build, where every order succeeds and every order is late.
- **Saturation**: CPU, memory, queue depth or connection pool use, which show that a version is heading for trouble before requests fail.
- **A business signal** where you have one: orders completed per minute, payment success rate. It catches errors that return 200 with the wrong content.

Then decide how to judge. There are two styles, and good analysis uses both.

1. **Absolute thresholds.** "Error ratio must stay below 1 percent; p95 below 300 ms." Simple, and meaningful if the thresholds come from your SLOs (C22). Weakness: if the stable version already runs at 0.8 percent errors, a canary at 0.9 passes.
2. **Comparison with the baseline.** "Canary p95 must not exceed twice the stable p95 plus 50 ms." This adapts to conditions that affect both versions equally (a busy hour, a slow dependency). The comparison must use the stable version at the **same time**, not a historical average, because load changes.

The lab's `analyze.py` applies, in order: no data means FAIL; too few requests means INCONCLUSIVE; error ratio above the threshold means FAIL; p95 above the threshold means FAIL; p95 more than twice the baseline plus 50 ms means FAIL; otherwise PASS. Those three verdicts, with exit codes 0, 1 and 2, are what make the analysis scriptable as a pipeline stage.

### 4.5 Progressive steps and bake time

A typical canary moves through steps such as **5, 25, 50 and 100 percent**. The shape is a trade-off. Small early steps limit the damage of a bad build; a long gap between steps catches slow problems (a memory leak, a cache that fills) at the cost of a longer release. After each step, the pipeline waits for the **bake time**, long enough for metrics to accumulate, then runs the analysis.

Choosing the numbers is engineering, not ritual:

- The bake time must cover at least a few scrape intervals and enough requests for the analysis to be meaningful (section 4.7). The lab uses 40 seconds with a 5-second scrape interval, which is a teaching value; production canaries commonly bake for minutes to hours.
- The first step should be small enough that a total failure is tolerable (5 percent of traffic broken for 40 seconds), yet large enough to produce data. For a quiet service, a larger first step or synthetic load is needed (section 4.7).
- The last step before 100 percent is often held longer, because it is the first time the canary carries half the load, and capacity or saturation problems appear there.
- **Aborting is the default.** On a failed analysis, or an analysis that cannot run (Prometheus unreachable), the safe action is to return to stable. Make "cannot decide" end in abort after a bounded number of retries, never in promotion.

### 4.6 The analysis as a pipeline stage

In the pipeline the canary becomes a loop with a decision at its heart:

```text
start canary (no traffic) -> wait ready
for each step:
    set weight
    bake
    analyse  -> PASS: continue | INCONCLUSIVE: extend bake (limited) | FAIL: abort
promote canary to stable
```

Three practical points. The **abort path is as important as the success path**: it must restore weight 0 for the canary, stop the canary, exit non-zero (so the pipeline run is red) and leave a log line that names the step and the reason. The **promotion** must not create a gap: the lab goes to canary-only, recreates the stable service with the new version, then goes back to stable-only. And the pipeline run must keep the **evidence**: the analysis output for each step is part of the release record, which in C11-L28 feeds the deployment events used for DORA metrics.

### 4.7 The statistics of small samples

A canary at 5 percent of 2 requests per second sees one request every 10 seconds: in a 40-second bake, **4 requests**. What can four requests tell you? Almost nothing. If all four succeed, the true error rate could still easily be 20 percent.

Here are numbers you can reproduce with the lab's `canary_stats.py`:

- At 80 requests per second and a 40-second bake, a 5 percent canary receives **160** requests; 25 percent gets 800.
- To show with 95 percent confidence that an error rate is below **1 percent** from a run with **zero** errors, you need **299** requests (the "rule of three" says about 3 divided by the rate, 300). To show below 0.1 percent you need **2,995**.
- With 120 requests and zero errors, the 95 percent interval for the true error rate is **0 to 3.1 percent**. With 2 errors in 120 it is **0.5 to 5.9 percent**: still consistent with a 1 percent rate. The interval is a Wilson interval.
- To tell a 1 percent error rate from a 3 percent rate reliably (80 percent power, 5 percent one-sided), you need about **605** requests on each side; from 2 percent, about **1,826**.

Practical consequences:

1. **Gross failures are easy to detect, subtle regressions are not.** A broken build that fails half its requests is obvious within a dozen requests; a regression from 1 to 2 percent needs thousands. Set expectations accordingly: a canary on a quiet service catches disasters, not drift.
2. **Require a minimum sample** and treat fewer requests as *inconclusive*, never as a pass. Extend the bake or hold the step.
3. **Compensate** by making the data: run **synthetic load** (a k6 script) through the proxy during the canary so that the canary sees enough requests, remembering it exercises only the paths you chose; make the first step larger on low-traffic services; or use longer bake times; or use a rate of requests that reflects the weight you can accept.
4. **Compare, do not just threshold,** when the sample is small: a ratio against a baseline can show a clear difference with fewer requests than proving an absolute bound.
5. **Do not stare at a single number.** Use several signals so that a failure of any one stops the release; with several checks, the chance that a good canary fails one by luck rises, which is another reason for generous thresholds and a retry (extension) rule.

### 4.8 Where Kubernetes takes this

The same loop, written declaratively, is what Argo Rollouts runs on Kubernetes: steps with `setWeight` and `pause`, and an `AnalysisTemplate` that queries Prometheus and decides success or failure, aborting and rolling back automatically. C15-L31 teaches it; the script you write here is the mechanism it automates, so you will be able to read its logs and judge its settings.

## 5. Architecture and working principles

### 5.1 The progression

```mermaid
%% C11-D13 Canary progression with analysis gates
%% Used in: C11-L23. Alt text: A flowchart of a canary release. The new version starts with no traffic, then receives 5, 25, 50 and 100 percent in steps. After each step the pipeline waits for the bake time and runs the analysis. A pass moves to the next step, an inconclusive result extends the bake a limited number of times, and a fail aborts the release and returns all traffic to the stable version. After the final step passes the canary is promoted to stable.
flowchart TD
    S["Start canary: new version ready, 0% traffic"] --> W5["Set weight 5%"]
    W5 --> B5["Bake time, then analysis"]
    B5 --> D5{"Verdict?"}
    D5 -- pass --> W25["Set weight 25%"]
    D5 -- inconclusive --> E5["Extend bake (limited)"] --> B5
    D5 -- fail --> A["ABORT: weight 0%, canary stopped, stable serves 100%"]
    W25 --> B25["Bake time, then analysis"]
    B25 --> D25{"Verdict?"}
    D25 -- pass --> W50["Set weight 50%"]
    D25 -- fail --> A
    W50 --> B50["Bake time, then analysis"]
    B50 --> D50{"Verdict?"}
    D50 -- pass --> W100["Set weight 100%"]
    D50 -- fail --> A
    W100 --> B100["Bake time, then analysis"]
    B100 --> D100{"Verdict?"}
    D100 -- pass --> P["Promote: canary version becomes stable"]
    D100 -- fail --> A
    classDef gate fill:#fde68a,stroke:#92400e,color:#1c1917
    classDef bad fill:#fecaca,stroke:#b91c1c,color:#1c1917
    classDef good fill:#bbf7d0,stroke:#166534,color:#1c1917
    class D5,D25,D50,D100 gate
    class A bad
    class P good
```

*Figure: a canary release as a loop of steps, each ending in an analysis gate. Yellow diamonds are the gates, red is the abort path, green is promotion.*

1. The new version starts as a **canary** with no traffic and must be ready.
2. The pipeline sets the first weight (5 percent) and waits for the **bake time**.
3. The analysis returns a verdict. **Pass** moves to the next step; **inconclusive** (too few requests) extends the bake a limited number of times; **fail** aborts.
4. The same cycle repeats at 25, 50 and 100 percent.
5. **Abort** sets the canary's weight to zero, stops it and fails the pipeline run. Stable never stopped serving.
6. After the 100 percent step passes, the canary version is **promoted**: it becomes the stable version and the canary is stopped.

Alt text: a flowchart in which a canary starts at zero traffic and moves through weights of 5, 25, 50 and 100 percent; after each step there is a bake time and an analysis with three outcomes: pass continues, inconclusive extends the bake a limited number of times, and fail aborts to a state where stable serves all traffic; after the last pass the canary is promoted to stable.

### 5.2 The lab architecture

```text
 k6 (80 req/s) --> nginx :8080 --(weights from upstream.conf)--> stable :3000   (track="stable")
                                                           \--> canary :3000   (track="canary")
 prometheus :9090 --scrapes every 5 s--> stable:3000/metrics, canary:3000/metrics
 canary.sh --reload--> nginx      canary.sh --runs--> analyze.py --queries--> prometheus
```

Four design points worth noticing.

- **The analysis asks Prometheus, not the proxy and not the application directly.** This puts the same data in front of the pipeline and a human looking at a graph, and it is how the production tools work. The price is a dependency: if Prometheus is down, the analysis cannot decide, and the pipeline must treat that as a failure.
- **The `track` label separates the versions.** Without it, a query for the error ratio would blend stable and canary, and a bad canary at 5 percent weight would be diluted into invisibility.
- **The queries exclude `/metrics`** from request counts, so the scraper's own requests do not inflate the sample.
- **Load comes from k6** at a steady rate, so that the number of requests the canary receives follows from the arithmetic of section 4.7.

### 5.3 The three queries

```promql
# requests the canary served in the window
sum(increase(http_requests_total{job="orders-api",track="canary",path!="/metrics"}[40s]))

# of which errors
sum(increase(http_requests_total{job="orders-api",track="canary",path!="/metrics",code=~"5.."}[40s]))

# p95 latency
histogram_quantile(0.95, sum by (le) (rate(http_request_duration_seconds_bucket{job="orders-api",track="canary"}[40s])))
```

`increase` counts requests, which the sample-size rule needs; `rate` is used inside the quantile because `histogram_quantile` works on rates of buckets. The window equals the bake time, so each analysis looks at exactly the period since the weight changed. `code=~"5.."` is a regular expression for any 5xx status.

The error ratio is computed in the script (errors divided by requests) and not in PromQL, for a practical reason: if there were no errors, the error series does not exist, and a PromQL division would return an empty result, which looks the same as "no data". The script treats a missing error series as zero but a missing *request* series as failure. This distinction, between "nothing bad happened" and "I could not see", is the crux of reliable analysis.

### 5.4 Why the decision logic is a separate, testable function

`evaluate()` in `analyze.py` is a pure function: numbers in, verdict out. That makes it testable without Prometheus (`--selftest` runs six scenarios and one fake Prometheus server). A decision that reacts automatically to production data should be tested the way any other code is, including the boring cases (no data, too few requests) that cause real incidents.

### 5.5 What changes with the traffic you have

| Situation | Effect | Compensation |
|---|---|---|
| High-traffic service | 5 percent is thousands of requests a minute | Short bake, small steps, tight thresholds |
| Low-traffic internal service | A few requests per minute | Synthetic load, a larger first step, long bake, absolute thresholds on gross failure only |
| Bursty or daily-cycle traffic | A canary at 3 a.m. proves little about noon | Time steps to include a busy period, or compare with a baseline at the same time |
| Many request types | The canary may not see the rare, risky path | Synthetic requests for those paths; business metrics |

## 6. Real-world engineering examples

These are illustrative scenarios.

**A latency regression with no errors.** A team released a change that made an inventory lookup 800 ms slower under load. Every request still succeeded, so the dashboards' error graph stayed flat and the canary would have promoted if it had checked only errors. The p95 criterion failed at the first step; the release stopped with 5 percent of requests slowed for under a minute.

**The canary that proved nothing.** A team added canary analysis to a service that handled 30 requests an hour. Their 5 percent step received one or two requests per bake; every analysis "passed" because zero of two requests had failed. After an outage they re-read the statistics: they added a minimum sample (anything below it was inconclusive and held the step), a synthetic load job of 20 requests a second against the canary during the release, and a rule that a canary on this service could only claim to detect gross failures.

**A good change that aborted.** A canary failed its p95 check because a batch job started on the same host during the bake, slowing both versions. Because the analysis also compared with the stable version, the relative rule would have passed; the absolute rule failed. The team decided to keep both rules and to retry once on failure before aborting, so that a single noisy window does not cancel a good release.

**A dashboard that disagreed with the pipeline.** A team's analysis used the label `job="orders"` while Prometheus labelled the targets `orders-api`. The query returned nothing, the script read a missing value as zero errors, and every canary passed for three weeks. The fix was one line (no data is a failure) and one test; the story is the starting point for C11-L24.

## 7. Technical demonstration

Section 7.1 runs on any machine with Python 3 (the lab's `files/` folder); the rest needs the lab's Docker environment. Output marked "illustrative" was not produced by a run in the authoring environment, which had no Docker.

### 7.1 The arithmetic (run for real)

```bash
python3 canary_stats.py steps --rps 80 --bake 40
python3 canary_stats.py zero --max-rate 0.01
python3 canary_stats.py wilson --errors 0 --requests 120
python3 canary_stats.py detect --p0 0.01 --p1 0.03
```

```text
weight     5%:      160 canary requests in 40 s at 80 req/s
weight    25%:      800 canary requests in 40 s at 80 req/s
weight    50%:     1600 canary requests in 40 s at 80 req/s
weight   100%:     3200 canary requests in 40 s at 80 req/s
299 requests with zero errors are needed to show the error rate is below 0.01 (95% confidence)
rule of three says about 300
0 errors in 120 requests: observed 0.0000, 95% interval 0.0000 to 0.0310
605 requests per group to distinguish 0.01 from 0.03 (80% power, 5% one-sided)
```

(These four commands were run with Python 3.13 on the lab's script; the first block is shown for 80 requests per second, the lab default.) Notice that 160 requests at the 5 percent step are enough for the analysis to catch gross failure but not enough to prove an error rate under 1 percent: for that you would need about 300 zero-error requests.

### 7.2 The decision function (run for real)

```bash
python3 analyze.py --selftest
```

```text
PASS selftest good: verdict PASS (150 requests, error ratio 0.0000, p95 0.048s)
PASS selftest slow: verdict FAIL (p95 0.975s > 0.3s; p95 0.975s is more than 2x baseline 0.048s + 50 ms)
PASS selftest errors: verdict FAIL (error ratio 0.133 > 0.01)
PASS selftest few requests: verdict INCONCLUSIVE (only 30 canary requests in the window, need 100)
PASS selftest no data: verdict FAIL (no data for the canary (wrong label, target down, or no traffic reached it))
PASS selftest relative: verdict FAIL (p95 0.250s is more than 2x baseline 0.048s + 50 ms)
PASS selftest: query() parses a sample and treats an empty result as no data
```

Each line starts with `PASS` when the verdict matched the expectation of that scenario (the word in `verdict` is the analysis's own answer). The `no data` case is the one to remember.

### 7.3 The split, by counting (illustrative)

```bash
./canary.sh start v2
./canary.sh weight 25
for i in $(seq 200); do curl -si localhost:8080/version | grep -i x-served-by; done | sort | uniq -c
```

```text
    150 X-Served-By: stable
     50 X-Served-By: canary
```

The counts will be near, not exactly, 150 and 50, because each NGINX worker keeps its own rotation. `./canary.sh abort` returns to 100 percent stable.

### 7.4 A good release (illustrative)

```text
[10:01:12] canary v2 is running and ready (no traffic yet)
[10:01:12] step 5%: weight set, baking 40s
[10:01:52] step 5%: PASS: 163 requests, error ratio 0.0000, p95 0.048s
[10:01:52] step 25%: weight set, baking 40s
[10:02:33] step 25%: PASS: 801 requests, error ratio 0.0000, p95 0.048s
...
[10:04:55] promoted v2 to stable
[10:04:55] release of v2 complete
```

### 7.5 A bad release (illustrative)

```text
[10:09:03] canary v3-slow is running and ready (no traffic yet)
[10:09:03] step 5%: weight set, baking 40s
[10:09:44] step 5%: FAIL: p95 0.975s > 0.3s; p95 0.975s is more than 2x baseline 0.048s + 50 ms
[10:09:44] ABORT at step 5%: rolling back to stable
[10:09:44] traffic is 100% stable again; canary stopped
```

The exit status is 1, so the pipeline run is red. In Prometheus, the graph of p95 by `track` shows the canary line near one second for under a minute, while stable stays flat; that picture is your evidence that customers were affected only briefly and only a few of them.

### 7.6 The PromQL by hand

In the Prometheus UI (`http://127.0.0.1:9090`) paste the p95 query for `track="stable"`. If it returns "no data", try `up{job="orders-api"}`: if that is empty too, the scrape job name differs from the one in your query. This two-step check (does the target exist, then does the metric exist) is the fastest way to debug an analysis that sees nothing.

## 8. Hands-on lab

**C11-LAB23: Canary release that rolls itself back** ([lab folder](../labs/LAB23_Canary_Release_That_Rolls_Itself_Back/README.md)). Automation: full. About 150 minutes (the automated check alone takes about 7 minutes).

With a provided Prometheus scraping the stand-in `orders-api`, and k6 generating 80 requests a second, you write `canary.sh`, the pipeline stage that shifts weight in steps and runs the analysis between them. You release a good version, which reaches 100 percent, and then a version built with `INVENTORY_LATENCY_MS=800`, which fails the latency analysis and returns traffic to stable at the first step. The abort must happen before 50 percent, shown in the pipeline log and in Prometheus.

**In-browser practice (SIM-PIPE, coming):** the website will offer a simulation in which you tune canary steps and analysis thresholds against simulated error rates and traffic levels, and see how many users a bad build reaches. Use it to build intuition for sample sizes; the lab is where you write the real stage.

Check your work with `bash check.sh` in the lab folder.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Every canary passes, even bad ones | The query matches no series and an empty result is read as "no errors" | Treat no data as failure; test the analysis with a deliberately bad build |
| Analysis fails on a good version | Thresholds tighter than normal noise; cold start inside the window; a shared noisy host | Compare with the baseline as well; retry once; widen thresholds with a reason |
| Analysis is always inconclusive | Too little traffic for the weight and window | Synthetic load, larger first step, longer bake |
| Canary share is not what you set | Both servers listed without weights; a failed reload; sticky routing | `nginx -T`; check reload result; know your stickiness |
| Users see inconsistent behaviour mid-journey | Per-request split | Route consistently by cookie or header hash; accept approximate proportions |
| Error ratio blended with stable | Query lacks the `track` label | Select by `track="canary"` and `track="stable"` separately |
| Promotion causes a blip | Canary stopped before stable is back | Go to canary-only, recreate stable, wait ready, then switch back |
| Pipeline green but canary still has traffic | Abort path does not reset the weight or exit non-zero | Abort sets weight 0, stops the canary, exits 1; test it |
| Prometheus down during release | The analysis cannot ask | Treat a failed query as failure after bounded retries |
| Percentile numbers look odd | Histogram bucket boundaries too coarse | Choose buckets around your thresholds |

**Debugging approach:** ask whether the data exists (`up`), whether it is labelled as you expect (query without the selector, read the labels), whether the sample size is enough (`increase` of the request counter), and only then whether the threshold is right.

## 10. Best practices

- Write the success criteria before the release, from SLOs, and keep them in the repository with the pipeline.
- Measure errors, latency and one saturation or business signal; use absolute thresholds and a comparison with stable at the same time.
- Treat "no data" and "too few requests" as non-pass; bound the retries; end in abort.
- Start small, step up in stages, hold the last step before 100 percent longer.
- Keep the decision logic in a tested function and the abort path as carefully tested as the success path.
- Separate versions by label; never analyse a blended metric.
- Make promotion gap-free; verify the final state from outside.
- Use synthetic load for low-traffic services and state in the design what the canary can and cannot detect.
- Keep the evidence of every analysis with the release record.
- Keep schema changes backwards compatible (C11-L21): two versions write to one database for the whole canary.

## 11. Knowledge check

1. **(Multiple choice)** A canary receives 5 percent of 3 requests per second for a 40-second bake. How many requests does it see on average? (a) 6, (b) 60, (c) 600, (d) 6,000.
2. **(Multiple choice)** The canary passed analysis but the new version is serving errors. Which cause is the most likely? (a) Prometheus is too fast; (b) The PromQL selector matches no series, and the script treated the empty result as zero errors; (c) NGINX weights add to 100; (d) The bake time was too short for the histogram.
3. **(Conceptual)** Explain why the error ratio should be computed for the canary alone and not for all traffic combined.
4. **(Conceptual)** Why does the lab's analysis return three verdicts and not two? What should a pipeline do with each?
5. **(Conceptual)** What does a p95 from `histogram_quantile` depend on besides the traffic itself?
6. **(Scenario)** Your service handles 100 requests per minute. Design the first step and bake time of a canary, state what it can detect and what it cannot, and name one compensation.
7. **(Scenario)** A canary at 25 percent shows an error ratio of 0.4 percent (against a threshold of 1 percent) from 800 requests, but the stable version's ratio at the same time is 0.02 percent. Do you promote? Discuss.
8. **(Scenario)** The abort path ran, but customers still reach the canary. List three things to check in order.
9. **(Practical)** Write the PromQL that gives the canary's error count in the last 60 seconds, and say what it returns if the canary has had no errors.
10. **(Conceptual)** Compare canary, blue-green and a feature flag for a change that alters how prices are rounded.

Answers are in `exercises/L23_answers.md`.

## 12. Practical assignment

**Add safety to the Brewbase canary.** Starting from the lab:

1. Extend `analyze.py` with a new rule that **fails the canary when its p99 is above 1 second or when the number of 5xx responses is greater than five in the window, whichever comes first**, with `--selftest` cases for both.
2. Add a **business signal**: the canary must create orders at a rate at least half that of stable per request received (hint: use `POST /orders` counts). Decide, and document, what to do when the signal has no data.
3. Release `v2` (good), `v3-slow` (latency) and a build with `BAD_CONFIG_KEY=true` (every order fails with 500); show the verdict and the step for each.
4. Write a **one-page analysis design**: signals, thresholds and why, the step plan and bake time, the minimum sample and what it implies for what the canary can detect (use `canary_stats.py` for the numbers), and the abort and retry policy.

Acceptance criteria: (1) all three releases behave as specified, with good reaching 100 percent and both bad versions aborted before 50 percent; (2) `python3 analyze.py --selftest` passes with your new cases; (3) a deliberately wrong job label makes the analysis fail, not pass; (4) the design page uses at least two numbers computed by `canary_stats.py`. Hints in `exercises/L23_hints.md`; reference solution in `exercises/L23_solution.md`.

## 13. Lesson summary

- A canary exposes a small share of real traffic to the new version, compares it with stable, widens the share only while the evidence stays good, and aborts automatically on failure.
- Weighted upstreams (`weight=` in NGINX, reloaded gracefully) are the control surface; the split is per request unless you hash on a stable key.
- Success criteria come from errors, latency, saturation and business signals, judged by absolute thresholds and by comparison with stable at the same time.
- The analysis is a testable function with three verdicts: pass, fail and inconclusive; no data is a failure, and every path ends in promotion or abort.
- Small samples limit what a canary can prove: about 299 zero-error requests are needed to show an error rate below 1 percent. Compensate with synthetic load, larger first steps, longer bakes and honest claims.
- Kubernetes automates the same loop with Argo Rollouts (C15-L31). Next, C11-L24 shows what goes wrong when deployments report success and are not what they seem.

## 14. Further learning

Optional:

- **CanaryRelease (Martin Fowler bliki)**, martinfowler.com: the short definition and its relation to blue-green.
- **Prometheus documentation**, Prometheus project (CNCF): querying basics, histograms and `histogram_quantile`.
- **Grafana k6 documentation**, Grafana Labs: scenarios and thresholds for the load generator.
- **Argo Rollouts documentation**, Argo Project (CNCF): analysis templates and canary steps on Kubernetes.
