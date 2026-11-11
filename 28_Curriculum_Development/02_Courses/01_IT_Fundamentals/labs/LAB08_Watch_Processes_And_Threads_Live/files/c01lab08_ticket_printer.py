#!/usr/bin/env python3
"""C01-LAB08: a deliberately hung Brewbase ticket printer (written for this course).

It starts three worker threads that wait forever for a printer that never answers,
and it ignores the polite stop request (SIGTERM). Ending it needs a forced kill (SIGKILL).
"""
import os
import signal
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
LOG = os.path.join(HERE, "printer.log")


def log(message):
    with open(LOG, "a", encoding="utf-8") as f:
        f.write(f"{time.strftime('%H:%M:%S')} printer pid={os.getpid()}: {message}\n")


def stuck_worker():
    while True:          # waiting for a printer that never replies
        time.sleep(5)


def ignore_polite_stop(signum, frame):
    log("received SIGTERM (polite stop request) but the print queue is stuck; ignoring it")


signal.signal(signal.SIGTERM, ignore_polite_stop)
for n in range(3):
    threading.Thread(target=stuck_worker, name=f"printer-worker-{n}", daemon=True).start()
log("started 3 worker threads; waiting for the printer forever")

while True:              # the main thread sleeps too, so the process state is S (sleeping)
    time.sleep(1)
