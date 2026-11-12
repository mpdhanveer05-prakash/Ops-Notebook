#!/usr/bin/env python3
"""C02-LAB10 'label printer' that starts short-lived children and never waits for them, leaving zombies.

It creates at most five children (so it cannot fill the process table), then just sleeps. It exits cleanly on
SIGTERM; its zombie children are then adopted and reaped by PID 1 (or the nearest subreaper).
"""
import os
import signal
import sys
import time

LOG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "spawner.log")
MAX_CHILDREN = 5


def log(message):
    with open(LOG, "a", encoding="utf-8") as fh:
        fh.write(f"{time.strftime('%H:%M:%S')} {message}\n")


def on_term(signum, frame):
    log("label-printer: received SIGTERM, exiting")
    sys.exit(0)


signal.signal(signal.SIGTERM, on_term)
log(f"label-printer started, pid={os.getpid()}")
children = 0
while True:
    if children < MAX_CHILDREN:
        pid = os.fork()
        if pid == 0:             # child: print one label and exit at once
            os._exit(0)
        children += 1
        log(f"printed label {children} in child {pid} (never waited for it)")
    time.sleep(2)
