# C16-L19 Observing cloud workloads: reference solution

The script and the experiment below were run on 2026-11-13 on the author's machine (Windows Git Bash, CPython 3.13) against the lab stand-in stack, after the lab's solution steps. Not run on Ubuntu 24.04. Numbers will differ on your machine.

## Part 1: `log_report.py`

```python
#!/usr/bin/env python3
"""log_report.py LOGFILE... : per-10-second buckets of requests, 5xx, error ratio and p95 latency, health probes excluded."""
import json, sys
from collections import defaultdict

PROBES = {"/healthz", "/readyz"}
buckets = defaultdict(list)           # bucket start -> [(status, ms)]
for path in sys.argv[1:]:
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                r = json.loads(line)
            except ValueError:
                continue              # tolerate a half-written last line
            if r.get("path") in PROBES:
                continue
            buckets[int(r["ts"] // 10) * 10].append((r["status"], r["ms"]))

def p95(values):
    values = sorted(values)
    return values[min(len(values) - 1, int(0.95 * len(values)))] if values else 0.0

print("bucket_start requests errors_5xx error_ratio p95_ms")
for b in sorted(buckets):
    rows = buckets[b]
    errs = sum(1 for s, _ in rows if s >= 500)
    print("%d %8d %10d %11.3f %7.1f" % (b, len(rows), errs, errs / len(rows), p95([m for _, m in rows])))
```

Run: `python log_report.py ~/c16-lab19/logs/api-1.jsonl ~/c16-lab19/logs/api-2.jsonl`. Output from the author's run:

```text
bucket_start requests errors_5xx error_ratio p95_ms
1794556980      138         12       0.087   541.6
1794556990       92         75       0.815   552.1
1794557000      161          0       0.000    77.1
1794557010        2          0       0.000    26.4
```

The second bucket (92 requests, 75 failures, ratio 0.815) is the window in which `inventory-api` was down; the p95 of about 550 ms in the first two buckets reflects the timeout of the inventory call on failing requests. In the first bucket the ratio is 0.087 because inventory stopped part-way through it. (The request column counts every non-probe request, including reads that follow each order in the load generator, so it is larger than the 240 orders sent.)

## Part 2: the missing-data experiment

With the stack running and the corrected alarm rule in `rules.json`, both replicas were stopped with `python minicloud.py stack kill api-1 --dir ...` and the same for `api-2`.

- With `"missing_data": "notbreaching"`, after 8 seconds the alert log gained no lines and `alerts_state.json` read `{"orders_api_error_rate": "OK"}`.
- After changing the rule to `"missing_data": "breaching"`, within 6 seconds the log showed `PENDING orders_api_error_rate no data (policy breaching)` followed by `FIRING orders_api_error_rate no data (policy breaching)`, and the state file read `FIRING`.

Explanation: with both replicas down there are no samples and no requests; an error ratio has no value; whether that counts as bad is a policy choice. For a service that must always have traffic, silence is the failure itself.

## Part 3: `volume.md` (sample)

If the measured average line size is 190 bytes (`wc -c` divided by `wc -l`) and the request rate is 50 per second:

```text
requests per day = 50 x 86,400          = 4,320,000
bytes per day    = 4,320,000 x 190      = 820,800,000  (0.82 GB)
30 days          = 0.8208 x 30          = 24.6 GB
90 days          = 0.8208 x 90          = 73.9 GB
```

(Replace with your measured values; the arithmetic steps are what is marked.)

## Marking notes

- The request column must exclude probes; a script that counts probe lines inflates the totals and fails the first criterion.
- Accept any bucket size if stated; accept nearest-rank or interpolated percentiles if stated.
- The missing-data evidence must show both states. A written explanation without the evidence earns half credit.
- Reject solutions that detect failures by searching for error message text.
