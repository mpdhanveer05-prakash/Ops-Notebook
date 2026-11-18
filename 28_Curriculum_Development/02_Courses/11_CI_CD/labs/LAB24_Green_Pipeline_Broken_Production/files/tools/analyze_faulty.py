#!/usr/bin/env python3
"""Canary analysis used by the pipeline today. Exit status 0 means the canary is healthy."""
import argparse
import json
import sys
import urllib.parse
import urllib.request


def value(prom, expr):
    url = f"{prom}/api/v1/query?" + urllib.parse.urlencode({"query": expr})
    result = json.load(urllib.request.urlopen(url, timeout=10))["data"]["result"]
    return float(result[0]["value"][1]) if result else 0.0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--prom", default="http://127.0.0.1:9090")
    ap.add_argument("--window", type=int, default=60)
    ap.add_argument("--job", default="orders")
    a = ap.parse_args()
    sel = f'job="{a.job}",track="canary"'
    total = value(a.prom, f"sum(increase(http_requests_total{{{sel}}}[{a.window}s]))")
    errors = value(a.prom, f'sum(increase(http_requests_total{{{sel},code=~"5.."}}[{a.window}s]))')
    ratio = errors / total if total else 0.0
    print(f"canary requests {total:.0f}, errors {errors:.0f}, error ratio {ratio:.3f}")
    return 0 if ratio <= 0.01 else 1


if __name__ == "__main__":
    sys.exit(main())
