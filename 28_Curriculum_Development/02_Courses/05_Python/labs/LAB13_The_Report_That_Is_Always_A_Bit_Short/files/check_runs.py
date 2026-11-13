#!/usr/bin/env python3
"""check_runs.py - run the report against a fresh mock for each of five seeds and compare with the mock's ground truth.

Usage: python check_runs.py MOCK_SCRIPT REPORT_SCRIPT [PORT]     prints PASS/FAIL lines, exits 1 on any failure.
"""
import json
import os
import re
import subprocess
import sys
import time
import urllib.request

mock, report = sys.argv[1], sys.argv[2]
port = int(sys.argv[3]) if len(sys.argv) > 3 else 8131
base = f"http://127.0.0.1:{port}"
fails = 0


def fetch(path):
    return json.load(urllib.request.urlopen(base + path, timeout=5))


for seed in (1, 2, 3, 4, 5):
    srv = subprocess.Popen([sys.executable, mock, "--port", str(port), "--seed", str(seed)],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        for _ in range(50):
            try:
                fetch("/healthz")
                break
            except OSError:
                time.sleep(0.1)
        t0 = time.monotonic()
        try:
            r = subprocess.run([sys.executable, report, base], env=dict(os.environ, BREWBASE_TOKEN="lab-token-123"),
                               capture_output=True, text=True, timeout=60)
            out = r.stdout
        except subprocess.TimeoutExpired:
            out = ""
            r = None
        took = time.monotonic() - t0
        truth = fetch("/_truth")["count"]
        stats = fetch("/_stats")
        m = re.search(r"inventory items: (\d+)", out)
        got = int(m.group(1)) if m else None
        problems = []
        if r is None or r.returncode != 0:
            problems.append("the report did not finish cleanly")
        if got != truth:
            problems.append(f"report says {got}, the dashboard (mock) says {truth}")
        if stats["violations"] > 0:
            problems.append(f"{stats['violations']} request(s) came back too soon after a 429/503 (no backoff)")
        if stats["requests"] > 40:
            problems.append(f"{stats['requests']} requests for at most 7 pages: a request storm")
        print(("FAIL " if problems else "PASS ") + f"seed {seed}: {truth} items, {stats['requests']} requests "
              f"({stats['429']} x 429, {stats['503']} x 503), {took:.1f} s"
              + ("; " + "; ".join(problems) if problems else ""))
        fails += bool(problems)
    finally:
        srv.terminate()
        srv.wait()
sys.exit(1 if fails else 0)
