# C05-L03 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: reading the targets</summary>

Loop over the file with `for line in f:`, `strip()` each line and `continue` on empty lines and comments. `host, _, port = line.rpartition(":")` splits at the last colon; `port.isdigit()` tells you whether the port is a number. Collect valid targets in a list (`waiting.append(line)`).
</details>

<details><summary>Hint 2: "do not test it again"</summary>

Each round, build a new list `still_down` with only the targets that failed, then replace `waiting` with it. The loop condition `while waiting:` ends the loop when the list becomes empty (an empty list is falsy).
</details>

<details><summary>Hint 3: the deadline</summary>

Compute `deadline = time.monotonic() + timeout_s` once, before the loop. After each round, if `time.monotonic() + interval_s > deadline`, there is no time for another round: print the failure and `sys.exit(2)`. Otherwise `time.sleep(interval_s)`.
</details>

<details><summary>Hint 4: testing it locally</summary>

`python3 -m http.server 18081 --bind 127.0.0.1` in another terminal opens a port; Ctrl+C closes it. Start one server, run your script, then start the second server a few seconds later and watch the round lines change.
</details>
