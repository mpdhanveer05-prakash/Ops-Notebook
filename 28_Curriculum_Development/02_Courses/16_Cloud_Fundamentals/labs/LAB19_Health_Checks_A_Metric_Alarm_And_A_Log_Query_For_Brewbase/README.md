# C16-LAB19: Health checks, a metric alarm and a log query for Brewbase

**Lesson:** C16-L19 Observing cloud workloads · **Time:** about 60 minutes · **Cost:** Free (no account, no network, no paid service)

## Objective

Wire readiness checks into a load balancer, add one alarm on the orders-api error rate, and find a failing request in JSON logs. Success means: stopping `inventory-api` fires your alarm, and the load balancer does not remove either `orders-api` replica from rotation, because both are still ready.

## Environment and cost

- **What runs:** `files/minicloud.py` starts small local processes on `127.0.0.1`: one database node, an `inventory-api` stub, two `orders-api` replicas (with `/healthz`, `/readyz`, `/metrics` and JSON logs), a health-checking load balancer on port 18000, and an alert evaluator. They model the behaviour of the real Brewbase services and of a cloud load balancer and alarm; they are not the real Brewbase containers and they are not Prometheus. (The syllabus describes a Compose stack plus Prometheus; this offline version needs only Python, and the concepts carry over one to one.)
- **Needs:** Bash (Linux, macOS, or Git Bash on Windows), Python 3.9 or newer, `curl`. `jq` is optional; a Python alternative is shown everywhere.
- **Ports used:** 18000, 18001, 18002, 18101, 18201 on 127.0.0.1.
- **Cost:** none. Nothing leaves your machine. There is no cloud account and no secret.

## Prerequisites

C16-L12 (a first deployment), the lesson text of C16-L19, and basic Bash and JSON reading.

## What you will build

```text
 client ──> load balancer :18000 ──probe /readyz──> api-1 :18001 ─┐
                                  └─probe /readyz─> api-2 :18002 ─┼──> db-a :18101
                                                                  └──> inventory-api :18201
 alert evaluator ──scrapes /metrics of api-1 and api-2 every second
```

## Steps

Set the working directory once: `export C16_LAB19_DIR="$HOME/c16-lab19"` (optional; this is the default).

### 1. Start the stack

```bash
bash setup.sh
```

Expected: `LAB19 ready in ... (healthy backends: 2)`. Move to the working directory: `cd ~/c16-lab19`.
All commands below use the helper `mc`. Define it once in your shell: `mc() { python3 "$HOME/c16-lab19/minicloud.py" "$@"; }` (use `python` if `python3` is not your interpreter; on Git Bash for Windows pass paths with `cygpath -m`).

### 2. Look at the three signals

```bash
curl -s localhost:18001/healthz; echo
curl -s localhost:18001/readyz; echo
curl -s localhost:18001/metrics
curl -s localhost:18000/lb/status
```

Expected: `orders-api zone A ok`, then `{"ready": true}`, then Prometheus-style counters such as `orders_api_requests_total{zone="A",code="200"} 12`, then the load balancer's view of both backends with `"healthy": true`. **Why:** `/healthz` says the process runs (liveness); `/readyz` says it can serve (here: the database answers); `/metrics` is what the alarm will scrape.

### 3. See why probing `/healthz` is the wrong choice, then fix it

Your starter `lb.json` probes `/healthz`. Make `api-1` not ready, without stopping it:

```bash
touch ~/c16-lab19/flags/api-1/not_ready
sleep 3
curl -s localhost:18000/lb/status | python3 -c 'import sys,json; print({k:v["healthy"] for k,v in json.load(sys.stdin)["backends"].items()})'
```

Expected with `/healthz`: `{'api-1': True, 'api-2': True}`: the load balancer still sends customers to a replica that says it is not ready. Now edit `lb.json` and change `"path": "/healthz"` to `"path": "/readyz"`, wait 3 seconds and look again:

Expected: `{'api-1': False, 'api-2': True}`. Remove the flag (`rm ~/c16-lab19/flags/api-1/not_ready`); after about 1.5 seconds (two good probes) `api-1` returns. **Why:** a load balancer should use the readiness signal. The load balancer re-reads `lb.json` every cycle; a real one applies changes through its API.

### 4. Make the alarm useful

`rules.json` holds a rule that can never fire (threshold 1.0, window 60 s, for 120 s, missing data ignored). Edit it so that it (a) fires when 10 percent or more of requests in a 5 second window are 5xx, (b) must hold for 2 seconds, and (c) treats "no data from any replica" as a breach.

```json
{"name": "orders_api_error_rate", "type": "error_ratio", "threshold": 0.1,
 "window_s": 5, "for_s": 2, "missing_data": "breaching", "min_requests": 5}
```

The evaluator re-reads the file every second. Watch it: `tail -f ~/c16-lab19/logs/alerts.log` (stop with Ctrl+C).

### 5. Run the incident

```bash
bash ~/c16-lab19/incident.sh
```

It sends 8 orders per second for 30 seconds, stops `inventory-api` at 6 seconds, takes a load balancer snapshot at 15 seconds, restarts `inventory-api`, and prints the alert events. Expected (times differ):

```text
alert events during the incident:
11:46:47 PENDING  orders_api_error_rate error_ratio=0.136 over 5s (11 of 81)
11:46:49 FIRING   orders_api_error_rate error_ratio=0.429 over 5s (27 of 63)
11:47:01 RESOLVED orders_api_error_rate error_ratio=0.029 over 5s (3 of 105)
```

Then inspect `lb_during.json`: both replicas must still be `healthy: true`. **Why:** `/readyz` checks only what an order cannot be served without (the database). Failing readiness because a downstream dependency is down would remove every replica at once and turn a partial failure into a total one.

### 6. Query the logs

Each replica writes one JSON object per request to `logs/api-1.jsonl` and `logs/api-2.jsonl`. Find the failing orders:

```bash
# with jq
jq -c 'select(.status == 502) | {ts, request_id, error}' ~/c16-lab19/logs/api-*.jsonl | head -3
# without jq
python3 - <<'PY'
import glob, json, os
for p in glob.glob(os.path.expanduser("~/c16-lab19/logs/api-*.jsonl")):
    for line in open(p):
        r = json.loads(line)
        if r["status"] == 502:
            print(r["ts"], r["request_id"], r.get("error"))
PY
```

Write the `request_id` of one failing request into `~/c16-lab19/failing_request.txt`. The text of the error depends on your operating system (a refused connection on Linux, a timeout on some Windows setups).

## Validation

```bash
bash check.sh
```

It checks: the load balancer probes `/readyz`; the rule has threshold 0.25 or lower, window 10 s or less, `for` 5 s or less, missing data `breaching`; `alerts_incident.log` shows `FIRING` then `RESOLVED`; both replicas were healthy in `lb_during.json`; `failing_request.txt` names a real 502 request in the logs.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL ... did not open port 18001` during setup | Another program uses the port, or an earlier run is still alive | `bash cleanup.sh`, then retry; or find the process using the port |
| `healthy backends: 0` | Replicas still starting | Wait a few seconds and look at `curl localhost:18000/lb/status`; read `logs/api-1.log` |
| No `FIRING` in `alerts_incident.log` | Threshold or window still at the starter values, or the evaluator is not running | Re-check `rules.json`; `mc stack ps --dir ~/c16-lab19` should list `alerts` as running |
| Both replicas unhealthy during the incident | You made `/readyz` depend on inventory-api (not possible in the shipped code) or left a `not_ready` flag | `ls flags/*`; remove the flag files |
| Windows: `No such file or directory` for `/tmp/...` | Windows Python cannot read Git Bash paths | Use `cygpath -m` as the scripts do, or run under WSL |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

Stops every process and deletes `~/c16-lab19`. Nothing else was created.

## Stretch goals

1. Add a second rule on average latency. (Hint: the evaluator only knows `error_ratio`; extend `cmd_alerts` in `minicloud.py` with a `latency` type using `orders_api_request_seconds_sum` and `_count`.)
2. Set `missing_data` to `notbreaching`, stop both replicas, and explain what the alarm does and why that is dangerous for a service that must always have traffic.
3. Estimate log volume: lines per request times the average line size times your daily request count, then compare with a retention period of 7 and of 90 days.
