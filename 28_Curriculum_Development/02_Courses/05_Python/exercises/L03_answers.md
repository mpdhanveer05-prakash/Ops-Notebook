# C05-L03 Knowledge check: answers

1. For `pct = 85` it prints `WARN`, which is right. For `pct = 95` it also prints `WARN`: the first condition `95 > 80` is already true, so the `elif pct > 90` branch is never reached. Test the most severe condition first, and use `>=` so the thresholds include their boundary: `if pct >= 90: CRIT elif pct >= 80: WARN else: OK`.

2. Falsy: `0`, `[]`, `None`, `0.0`, `{}`. Truthy: `"0"`, `" "`, `"False"` (non-empty strings are always truthy, whatever they say).

3. `if 200 <= status < 300:`

4. ```python
   for number, line in enumerate(lines, start=1):
       if line == "END":
           break
       if line.startswith("#"):
           continue
       print(number, line)
   ```
   Testing `END` first is a choice: a line `END` stops the loop even if you later decide comments may contain it.

5. Risk 1: if the connection never succeeds the loop runs forever (no deadline). Risk 2: `try_connect` itself may hang without a timeout, so even a deadline would never be checked. (Also, it sleeps once more after success.) Rewrite:
   ```python
   deadline = time.monotonic() + 60
   while True:
       if try_connect(timeout=2):        # each attempt bounded
           break
       if time.monotonic() + 5 > deadline:
           print("CRITICAL - not up after 60 s")
           sys.exit(2)
       time.sleep(5)
   ```

6. `time.time()` is the wall clock, which can jump forwards or backwards when NTP corrects it or an administrator changes the time; a jump could end the wait early or extend it indefinitely. `time.monotonic()` only moves forward at a steady rate and is meant for measuring intervals.

7. It depends on the number of CPUs (and on what the load consists of). A load of 6.0 on a 2-CPU VM means three times more runnable work than CPUs; on a 32-CPU host it is light. Divide by `os.cpu_count()` and set thresholds per CPU, for example warn at 1.5 and critical at 3.0 per CPU. Also check whether the load is CPU or I/O wait (`top`, `vmstat`), because Linux counts processes in uninterruptible disk wait too.

8. An uncaught exception exits with code 1, so the monitor shows **WARNING** with an empty or confusing message: a broken check looks like a mild problem. The script should catch the expected error for that mount and report it deliberately, either `CRITICAL - /var/lib/brewbase is not mounted` (exit 2) if a missing mount is an incident, or `UNKNOWN - cannot read /data: ...` (exit 3) if the check cannot judge. C05-L08 shows how.
