# C05-L03 Practical assignment: reference solution

```python
#!/usr/bin/env python3
"""Wait until every orders-api replica in TARGETS_FILE accepts TCP connections.

Usage: wait_healthy.py TARGETS_FILE      (lines of host:port; # comments and blank lines ignored)
Environment: WAIT_TIMEOUT (seconds, default 60), WAIT_INTERVAL (seconds, default 5)
Exit: 0 all up, 2 deadline passed, 3 bad input.
"""
import os
import socket
import sys
import time

if len(sys.argv) != 2:
    print("UNKNOWN - usage: wait_healthy.py TARGETS_FILE")
    sys.exit(3)
timeout_s = float(os.environ.get("WAIT_TIMEOUT", "60"))
interval_s = float(os.environ.get("WAIT_INTERVAL", "5"))

waiting = []                      # replicas not yet seen up, as "host:port" strings
with open(sys.argv[1], encoding="utf-8") as f:
    for line in f:
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        host, _, port = line.rpartition(":")
        if not host or not port.isdigit():
            print(f"UNKNOWN - bad target line: {line!r}")
            sys.exit(3)
        waiting.append(line)
if not waiting:
    print("UNKNOWN - no targets in file")
    sys.exit(3)

total = len(waiting)
deadline = time.monotonic() + timeout_s
round_no = 0
while waiting:
    round_no += 1
    still_down = []
    for target in waiting:
        host, _, port = target.rpartition(":")
        try:
            with socket.create_connection((host, int(port)), timeout=2):
                pass                                  # it answered: up
        except OSError:
            still_down.append(target)
    waiting = still_down
    up = total - len(waiting)
    detail = f" (waiting for {', '.join(waiting)})" if waiting else ""
    print(f"round {round_no}: {up}/{total} up{detail}")
    if not waiting:
        break
    if time.monotonic() + interval_s > deadline:
        print(f"CRITICAL - gave up after {timeout_s:g} s; down: {', '.join(waiting)}")
        sys.exit(2)
    time.sleep(interval_s)

print(f"OK - all {total} replicas up")
sys.exit(0)
```

Recorded with CPython 3.13 using a small harness that opened ports 18081 and 18082 at once and 18083 after 8 seconds:

```text
$ WAIT_TIMEOUT=30 WAIT_INTERVAL=3 python3 wait_healthy.py t.txt; echo "exit $?"
round 1: 2/3 up (waiting for 127.0.0.1:18083)
round 2: 2/3 up (waiting for 127.0.0.1:18083)
round 3: 3/3 up
OK - all 3 replicas up
exit 0

$ WAIT_TIMEOUT=6 WAIT_INTERVAL=2 python3 wait_healthy.py t2.txt; echo "exit $?"     # 18089 never opens
round 1: 1/2 up (waiting for 127.0.0.1:18089)
round 2: 1/2 up (waiting for 127.0.0.1:18089)
CRITICAL - gave up after 6 s; down: 127.0.0.1:18089
exit 2

$ python3 wait_healthy.py empty.txt; echo "exit $?"
UNKNOWN - no targets in file
exit 3
```

The run took 10.3 s, 6.2 s and 0.2 s. (It was recorded on Windows, where a refused local connection takes about two seconds to fail; on Linux it fails at once, so you may see one more round before the deadline.)

## Marking notes

- The `while` loop must end: either `waiting` becomes empty or the deadline check exits. A loop without a deadline fails the assignment.
- The deadline is checked **before** sleeping, so the script never sleeps past it; total time is at most `WAIT_TIMEOUT` plus one round of connection attempts.
- Replicas already up are not retried (the list `waiting` shrinks).
- `rpartition(":")` (split at the last colon) is better than `split(":")`, which breaks on IPv6 literals; full IPv6 support is not required.
- Exit 3 for an empty file or a bad port; a crash with a traceback (exit 1) is not acceptable.
- Accept equivalent output wording as long as the round number, the up count and the waiting targets appear.
