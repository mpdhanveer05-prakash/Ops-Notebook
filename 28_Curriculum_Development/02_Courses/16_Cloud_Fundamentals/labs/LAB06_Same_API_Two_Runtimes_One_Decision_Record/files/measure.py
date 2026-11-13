#!/usr/bin/env python3
"""Measure start time and memory of the orders-api stand-in (C16-LAB06).

Usage:
  measure.py process OUT_CSV             start orders_api.py as a process, measure, stop it
  measure.py record NAME START_S MEM_MB OUT_CSV   append a row measured by hand or by measure_container.sh
"Start time" = seconds from launching the process until /readyz first answers 200.
"Memory"     = resident memory in MB after 20 requests (ps, /proc or tasklist; 'n/a' if none works).
"""
import csv
import os
import subprocess
import sys
import time
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = int(os.environ.get("PORT", "3000"))


def get(path, timeout=1.0):
    with urllib.request.urlopen(f"http://127.0.0.1:{PORT}{path}", timeout=timeout) as r:
        return r.status


def rss_mb(pid):
    try:
        with open(f"/proc/{pid}/status") as f:
            for line in f:
                if line.startswith("VmRSS:"):
                    return round(int(line.split()[1]) / 1024, 1)
    except OSError:
        pass
    try:
        out = subprocess.run(["ps", "-o", "rss=", "-p", str(pid)], capture_output=True, text=True, timeout=5).stdout.strip()
        if out:
            return round(int(out) / 1024, 1)
    except (OSError, ValueError, subprocess.SubprocessError):
        pass
    try:
        out = subprocess.run(["tasklist", "/FI", f"PID eq {pid}", "/FO", "CSV", "/NH"], capture_output=True, text=True, timeout=5).stdout
        field = out.strip().split('","')[-1].strip('"').replace(",", "").replace(".", "").replace(" K", "").replace("\xa0", "").strip()
        return round(int(field.split()[0]) / 1024, 1)
    except (OSError, ValueError, IndexError, subprocess.SubprocessError):
        return "n/a"


def append(out_csv, name, start_s, mem_mb):
    new = not os.path.exists(out_csv)
    with open(out_csv, "a", newline="") as f:
        w = csv.writer(f)
        if new:
            w.writerow(["runtime", "start_seconds", "memory_mb"])
        w.writerow([name, start_s, mem_mb])
    print(f"recorded {name}: start {start_s} s, memory {mem_mb} MB -> {out_csv}")


def measure_process(out_csv):
    env = dict(os.environ, PORT=str(PORT))
    t0 = time.time()
    p = subprocess.Popen([sys.executable, os.path.join(HERE, "orders_api.py")], env=env)
    try:
        while True:
            try:
                if get("/readyz") == 200:
                    break
            except Exception:
                pass
            if time.time() - t0 > 30:
                sys.exit("FAIL orders-api did not become ready within 30 s")
            time.sleep(0.05)
        start_s = round(time.time() - t0, 2)
        for _ in range(20):
            get("/healthz")
        append(out_csv, "process", start_s, rss_mb(p.pid))
    finally:
        p.terminate()
        p.wait(timeout=10)


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "process":
        measure_process(sys.argv[2])
    elif len(sys.argv) == 6 and sys.argv[1] == "record":
        append(sys.argv[5], sys.argv[2], sys.argv[3], sys.argv[4])
    else:
        sys.exit(__doc__)
