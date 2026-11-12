#!/usr/bin/env python3
"""brewbase-tracer: a 'temporary' request tracer someone left running (C02-LAB17 fault).

It opens DIR/trace.log and DIR/trace.log.1 for appending, keeps both open forever, and appends one line to
trace.log every 5 seconds. Because it never closes trace.log.1, deleting that file does not free its space.
Usage: python3 tracer.py DIR
"""
import os
import sys
import time

d = sys.argv[1]
old = open(os.path.join(d, "trace.log.1"), "a")       # held open on purpose, never written
cur = open(os.path.join(d, "trace.log"), "a")
print(f"brewbase-tracer: tracing to {d}/trace.log (fds {cur.fileno()}, {old.fileno()})", flush=True)
while True:
    try:
        cur.write(time.strftime("%Y-%m-%dT%H:%M:%S") + " TRACE sampled 120 requests, p99 41 ms\n")
        cur.flush()
    except OSError as exc:
        print(f"brewbase-tracer: write failed: {exc.strerror}", flush=True)
    time.sleep(5)
