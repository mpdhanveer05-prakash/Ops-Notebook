#!/usr/bin/env python3
"""Canary analysis: ask Prometheus how the canary is doing and print a verdict.

  analyze.py --prom http://127.0.0.1:9090 --window 40 [--job orders-api] [--track canary] [--baseline stable]
  analyze.py --selftest

Verdicts and exit codes:   PASS 0   FAIL 1   INCONCLUSIVE 2 (too few requests to judge)
Rules, in order (thresholds can be changed with environment variables):
  1. no data for the canary at all                       -> FAIL   ("no data is not good news")
  2. fewer than MIN_REQUESTS canary requests in the window -> INCONCLUSIVE
  3. canary error ratio > MAX_ERROR_RATIO (default 0.01)   -> FAIL
  4. canary p95 latency > MAX_P95_S (default 0.3 s)        -> FAIL
  5. canary p95 more than 2x baseline p95 plus 50 ms       -> FAIL
  otherwise PASS.
Standard library only.
"""
import argparse
import json
import math
import os
import sys
import threading
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, HTTPServer

MAX_ERROR_RATIO = float(os.environ.get("MAX_ERROR_RATIO", "0.01"))
MAX_P95_S = float(os.environ.get("MAX_P95_S", "0.3"))
MIN_REQUESTS = float(os.environ.get("MIN_REQUESTS", "100"))


def query(prom, expr):
    """Run an instant query; return the first sample's value as a float, or None when there is no data."""
    url = f"{prom}/api/v1/query?" + urllib.parse.urlencode({"query": expr})
    with urllib.request.urlopen(url, timeout=10) as resp:
        body = json.load(resp)
    if body.get("status") != "success":
        raise RuntimeError(f"Prometheus said: {body}")
    result = body["data"]["result"]
    if not result:
        return None
    value = float(result[0]["value"][1])
    return None if math.isnan(value) else value


def queries(job, track, window):
    sel = f'job="{job}",track="{track}",path!="/metrics"'
    w = f"{window}s"
    return {
        "requests": f"sum(increase(http_requests_total{{{sel}}}[{w}]))",
        "errors": f'sum(increase(http_requests_total{{{sel},code=~"5.."}}[{w}]))',
        "p95": f"histogram_quantile(0.95, sum by (le) (rate(http_request_duration_seconds_bucket{{job=\"{job}\",track=\"{track}\"}}[{w}])))",
    }


def collect(prom, job, track, window):
    return {name: query(prom, expr) for name, expr in queries(job, track, window).items()}


def evaluate(canary, baseline):
    """Pure decision function: returns (verdict, reasons)."""
    reasons = []
    if canary["requests"] is None or canary["p95"] is None:
        return "FAIL", ["no data for the canary (wrong label, target down, or no traffic reached it)"]
    n = canary["requests"]
    if n < MIN_REQUESTS:
        return "INCONCLUSIVE", [f"only {n:.0f} canary requests in the window, need {MIN_REQUESTS:.0f}"]
    errors = canary["errors"] or 0.0
    ratio = errors / n
    if ratio > MAX_ERROR_RATIO:
        reasons.append(f"error ratio {ratio:.3f} > {MAX_ERROR_RATIO}")
    if canary["p95"] > MAX_P95_S:
        reasons.append(f"p95 {canary['p95']:.3f}s > {MAX_P95_S}s")
    base_p95 = baseline.get("p95") if baseline else None
    if base_p95 is not None and canary["p95"] > 2 * base_p95 + 0.05:
        reasons.append(f"p95 {canary['p95']:.3f}s is more than 2x baseline {base_p95:.3f}s + 50 ms")
    return ("FAIL", reasons) if reasons else ("PASS", [f"{n:.0f} requests, error ratio {ratio:.4f}, p95 {canary['p95']:.3f}s"])


def selftest():
    cases = [
        ("good", {"requests": 150, "errors": 0, "p95": 0.0475}, {"p95": 0.0475}, "PASS"),
        ("slow", {"requests": 150, "errors": 0, "p95": 0.975}, {"p95": 0.0475}, "FAIL"),
        ("errors", {"requests": 150, "errors": 20, "p95": 0.04}, {"p95": 0.0475}, "FAIL"),
        ("few requests", {"requests": 30, "errors": 0, "p95": 0.04}, {"p95": 0.0475}, "INCONCLUSIVE"),
        ("no data", {"requests": None, "errors": None, "p95": None}, {"p95": 0.0475}, "FAIL"),
        ("relative", {"requests": 150, "errors": 0, "p95": 0.25}, {"p95": 0.0475}, "FAIL"),
    ]
    bad = 0
    for name, c, b, want in cases:
        got, why = evaluate(c, b)
        print(("PASS" if got == want else "FAIL"), f"selftest {name}: verdict {got} ({'; '.join(why)})")
        bad += got != want

    # the HTTP side, against a tiny fake Prometheus
    class Fake(BaseHTTPRequestHandler):
        def do_GET(self):
            q = urllib.parse.parse_qs(urllib.parse.urlsplit(self.path).query)["query"][0]
            data = [] if "nodata" in q else [{"metric": {}, "value": [0, "42.5"]}]
            body = json.dumps({"status": "success", "data": {"resultType": "vector", "result": data}}).encode()
            self.send_response(200); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)

        def log_message(self, *a):
            pass
    srv = HTTPServer(("127.0.0.1", 0), Fake)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    base = f"http://127.0.0.1:{srv.server_port}"
    ok = query(base, "up") == 42.5 and query(base, "nodata") is None
    print("PASS" if ok else "FAIL", "selftest: query() parses a sample and treats an empty result as no data")
    srv.shutdown()
    return 1 if bad or not ok else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--prom", default="http://127.0.0.1:9090")
    ap.add_argument("--window", type=int, default=40)
    ap.add_argument("--job", default="orders-api")
    ap.add_argument("--track", default="canary")
    ap.add_argument("--baseline", default="stable")
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args()
    if a.selftest:
        return selftest()
    canary = collect(a.prom, a.job, a.track, a.window)
    baseline = collect(a.prom, a.job, a.baseline, a.window)
    verdict, reasons = evaluate(canary, baseline)
    print(f"{verdict}: " + "; ".join(reasons))
    return {"PASS": 0, "FAIL": 1, "INCONCLUSIVE": 2}[verdict]


if __name__ == "__main__":
    sys.exit(main())
