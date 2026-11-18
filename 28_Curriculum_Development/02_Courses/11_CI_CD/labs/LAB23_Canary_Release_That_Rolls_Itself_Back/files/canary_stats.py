#!/usr/bin/env python3
"""The statistics of low-traffic canaries, as numbers you can run. Standard library only.

  canary_stats.py steps --rps 60 --bake 40 --weights 5 25 50 100    requests each step gives the canary
  canary_stats.py zero  --max-rate 0.01                             requests needed so that ZERO errors proves rate <= max (95%)
  canary_stats.py wilson --errors 2 --requests 120                  95% interval for the true error rate
  canary_stats.py detect --p0 0.01 --p1 0.03                        requests per group to tell 1% from 3% (80% power, 5% one-sided)
"""
import argparse
import math
from statistics import NormalDist


def wilson(k, n, z=1.959964):
    p = k / n
    centre = p + z * z / (2 * n)
    margin = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n))
    denom = 1 + z * z / n
    return (centre - margin) / denom, (centre + margin) / denom


def zero_errors_needed(max_rate, confidence=0.95):
    """Smallest n with (1 - max_rate)^n <= 1 - confidence: n zero-error requests prove rate < max_rate."""
    return math.ceil(math.log(1 - confidence) / math.log(1 - max_rate))


def detect_n(p0, p1, alpha=0.05, power=0.8):
    """Per-group sample size for a one-sided two-proportion z test (normal approximation)."""
    nd = NormalDist()
    za, zb = nd.inv_cdf(1 - alpha), nd.inv_cdf(power)
    pbar = (p0 + p1) / 2
    num = (za * math.sqrt(2 * pbar * (1 - pbar)) + zb * math.sqrt(p0 * (1 - p0) + p1 * (1 - p1))) ** 2
    return math.ceil(num / (p1 - p0) ** 2)


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("steps"); s.add_argument("--rps", type=float, required=True); s.add_argument("--bake", type=float, required=True)
    s.add_argument("--weights", type=float, nargs="+", default=[5, 25, 50, 100])
    z = sub.add_parser("zero"); z.add_argument("--max-rate", type=float, required=True)
    w = sub.add_parser("wilson"); w.add_argument("--errors", type=int, required=True); w.add_argument("--requests", type=int, required=True)
    d = sub.add_parser("detect"); d.add_argument("--p0", type=float, required=True); d.add_argument("--p1", type=float, required=True)
    a = ap.parse_args()
    if a.cmd == "steps":
        for wt in a.weights:
            print(f"weight {wt:>5.0f}%: {a.rps * a.bake * wt / 100:>8.0f} canary requests in {a.bake:.0f} s at {a.rps:g} req/s")
    elif a.cmd == "zero":
        print(f"{zero_errors_needed(a.max_rate)} requests with zero errors are needed to show the error rate is below {a.max_rate:g} (95% confidence)")
        print(f"rule of three says about {3 / a.max_rate:.0f}")
    elif a.cmd == "wilson":
        lo, hi = wilson(a.errors, a.requests)
        print(f"{a.errors} errors in {a.requests} requests: observed {a.errors / a.requests:.4f}, 95% interval {lo:.4f} to {hi:.4f}")
    elif a.cmd == "detect":
        print(f"{detect_n(a.p0, a.p1)} requests per group to distinguish {a.p0:g} from {a.p1:g} (80% power, 5% one-sided)")


if __name__ == "__main__":
    main()
