#!/usr/bin/env python3
"""C02-LAB10 'stock sync' that catches SIGTERM and ignores it, logging that it did.

Only SIGKILL (which cannot be caught) ends it. The log proves whether SIGTERM was tried first.
"""
import os
import signal
import time

LOG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "stubborn.log")


def log(message):
    with open(LOG, "a", encoding="utf-8") as fh:
        fh.write(f"{time.strftime('%H:%M:%S')} {message}\n")


def on_term(signum, frame):
    log("stock-sync: received SIGTERM, ignoring it (busy!)")


signal.signal(signal.SIGTERM, on_term)
log(f"stock-sync started, pid={os.getpid()}")
while True:
    time.sleep(1)
