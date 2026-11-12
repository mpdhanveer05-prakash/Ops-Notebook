#!/usr/bin/env python3
"""C02-LAB10 'menu statistics' report stuck in a loop: uses a whole CPU until stopped.

It is legitimate work in the story (the report must finish one day), so the right move is to lower its
priority, not to kill it.
"""
import os
import time

LOG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "hog.log")

with open(LOG, "a", encoding="utf-8") as fh:
    fh.write(f"{time.strftime('%H:%M:%S')} menu-stats report started, pid={os.getpid()}\n")

value = 0
while True:                      # busy loop: always runnable, state R
    value = (value * 31 + 7) % 1000003
