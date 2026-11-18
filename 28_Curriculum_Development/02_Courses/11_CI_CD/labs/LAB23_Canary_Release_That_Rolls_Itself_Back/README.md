# C11-LAB23 Canary release that rolls itself back

> Lesson: [C11-L23 Canary deployment with automated analysis](../../lessons/L23_Canary_Deployment_With_Automated_Analysis.md) · Tier: `local-containers` · Cost: free · About 150 minutes · Status: draft, not yet run with Docker

## Objective

Build the pipeline stage that releases a canary: shift weight to the new version in steps (5, 25, 50, 100 percent), run an analysis query against Prometheus after each step, and abort and return all traffic to the stable version when the analysis fails. Release a good version, which reaches 100 percent, then a version with the `INVENTORY_LATENCY_MS` failure switch set, which is aborted before 50 percent. Success: both runs behave as specified, shown in the pipeline log and in Prometheus.

## Environment and cost

Ubuntu 24.04 with Docker Engine, Compose v2, `curl`, `python3`. Images: `python:3.12-slim`, `nginx:stable-alpine`, `prom/prometheus` (default tag `v3.5.0`, override with `PROM_IMAGE`), `grafana/k6`. Free; no accounts. Ports 8080 (router), 9090 (Prometheus), 3301 and 3302 (stable and canary, private) on 127.0.0.1. About 600 MB of RAM. The full check takes about 7 minutes because each step bakes for 40 seconds.

## Prerequisites

Sections 1 to 8 of C11-L23, the blue-green lab (C11-LAB22) and the PromQL refresher (C25-L03 and C25-L04): this lab supplies the queries, you only need to read them.

## Tools and versions

Record `docker compose version`, the Prometheus version shown at `http://127.0.0.1:9090/api/v1/status/buildinfo`, and the k6 version. The stand-in application exposes `/metrics` with `http_requests_total{method,path,code}` and a `http_request_duration_seconds` histogram (buckets 0.05, 0.1, 0.25, 0.5, 1, 2.5 seconds). Prometheus adds the labels `job="orders-api"` and `track="stable"` or `"canary"`.

## What you will build

```text
~/c11-lab23/
  compose.yaml       stable, canary (profile "canary"), nginx, prometheus
  nginx/conf.d/      upstream.conf: regenerated with weights by canary.sh
  prometheus.yml     scrapes both tracks every 5 s
  analyze.py         the analysis: PASS, FAIL or INCONCLUSIVE from three PromQL queries (given)
  canary_stats.py    the statistics of small samples (given)
  canary.sh          YOU WRITE THIS: start, weight, abort, promote, release
```

## Steps

1. `bash setup.sh`, then `cd ~/c11-lab23`. Three images exist: `v1` (stable, running), `v2` (good) and `v3-slow` (built with `INVENTORY_LATENCY_MS=800`).
2. Read `analyze.py` (rules in the header) and run `python3 analyze.py --selftest`. All lines should start with `PASS`. Which rule would a build that returns HTTP 500 for every order trip? Which would the slow build trip?
3. Read the queries in `queries()`. Open `http://127.0.0.1:9090`, paste the error-ratio and p95 queries for `track="stable"` once load is running (step 5) and compare the numbers with what `analyze.py` prints.
4. Do the arithmetic before writing code: `python3 canary_stats.py steps --rps 80 --bake 40`. How many requests does the canary get at 5 percent? Is that above `MIN_REQUESTS` (100)? Run it again with `--rps 2` and say what you would change.
5. Start load: `RATE=80 K6_NAME=c11-k6 ./run-k6.sh 900s > k6.log 2>&1 &` and wait about 25 seconds so Prometheus has a baseline. (Stop it at the end with `docker stop c11-k6`.)
6. Write `canary.sh` with these commands:
   - `start TAG`: start the canary container with that tag (`CANARY_TAG=TAG docker compose --profile canary up -d --no-deps --force-recreate canary`) and wait for readiness on port 3302.
   - `weight PERCENT`: rewrite `nginx/conf.d/upstream.conf` with weights (0 = stable only, 100 = canary only), then `nginx -t` and reload.
   - `abort`: weight 0 and stop the canary.
   - `promote TAG`: make the tag the new stable version without dropping traffic (go to canary-only, recreate stable, wait, go to stable-only, stop the canary).
   - `release TAG`: start, then for each step set the weight, bake 40 seconds, run `analyze.py`; exit code 0 continues, 1 aborts, 2 extends the bake up to twice and then aborts; finally promote.
7. Try the split by hand: `./canary.sh start v2; ./canary.sh weight 25`, then count `X-Served-By` over 200 requests: `for i in $(seq 200); do curl -si localhost:8080/version | grep -i x-served-by; done | sort | uniq -c`. Expect roughly 150 stable and 50 canary. Run `./canary.sh abort`.
8. Release the good version and read the log: `./canary.sh release v2 | tee canary-good.log`. Expected: four steps each ending in a `PASS:` line with request counts, then `promoted v2 to stable` and `release of v2 complete`. `curl -s localhost:8080/version` reports `v2`.
9. Release the slow version: `./canary.sh release v3-slow | tee canary-bad.log; echo "exit $?"`. Expected: at step 5 the analysis prints `FAIL: p95 0.9... > 0.3s`, then `ABORT at step 5%`, `traffic is 100% stable again`, exit 1.
10. Prove it in Prometheus: graph `histogram_quantile(0.95, sum by (le, track) (rate(http_request_duration_seconds_bucket[30s])))` over the last 15 minutes. The canary line rises to about 1 second and then disappears when the canary stops, and the stable line stays flat. Take a screenshot or paste the numbers into your notes.

## Validation

```bash
bash check.sh
```

It checks the analysis self-test; that weight 25 sends a quarter of requests (30 to 70 of 200) to the canary; that abort restores 100 percent stable; that the good release exits 0, passes through step 100 and leaves everyone on v2; that the slow release exits non-zero with an `ABORT` at 5 or 25 percent and never reaches 50 percent; that 20 of 20 requests are back on stable v2; and that Prometheus holds the canary's series.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `analyze.py` says `FAIL: no data for the canary` | Wrong label in the query, canary not scraped yet, or no traffic reached it | Query `up{job="orders-api"}` in Prometheus; check `track` labels; check k6 is running |
| `INCONCLUSIVE: only N canary requests` | Load too low for the weight and window | Raise `RATE`, lengthen the bake, or lower the first step's demand (see step 4) |
| Weighted split shows 50/50 | Both servers listed without weights, or the reload failed | `docker compose exec nginx nginx -T | grep -A4 upstream` |
| Good release aborted on p95 | Window includes a cold start or a machine under CPU pressure | Check k6 and the host load; raise `MAX_P95_S` only with a reason |
| Prometheus target `canary` is down | Container not running or wrong network name | `docker compose ps`; targets page `http://127.0.0.1:9090/targets` |
| Docker pull of the Prometheus image fails | Tag unavailable or no network | Choose a current tag and set `PROM_IMAGE` |
| k6 uses too much CPU | Rate too high for the VM | Lower `RATE` (and the sample-size arithmetic changes) |

## Cleanup

```bash
bash cleanup.sh
```

## Stretch goals

- Add a saturation check (for example CPU or in-flight requests) to the analysis.
- Make step weights and bake time options of `canary.sh release`.
- Add a `BAD_CONFIG_KEY` build and show which rule catches it and how quickly.
- Use `canary_stats.py detect` to compute the sample you would need to tell a 1 percent error ratio from 2 percent, and decide what that means for the first step.
