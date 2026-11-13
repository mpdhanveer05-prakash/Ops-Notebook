# C05-L05 Knowledge check: answers

1. It returns `None`. The typical bug is a function that computes a value but forgets `return`; the caller then gets `None` and fails later, far from the cause (`TypeError: 'NoneType' object is not subscriptable`, or a comparison with `None` that is always false). (Objective 1.)

2. `f(1)` returns `(1, 2, (), 0)`; `f(1, 5, 6, 7)` returns `(1, 5, (6, 7), 0)` (the extra positional arguments are collected into the tuple `args`); `f(1, c=9)` returns `(1, 2, (), 9)` (`c` can only be passed by keyword because it follows `*args`).

3. Python sees an assignment to `count` inside the function, so it treats `count` as **local** for the whole function; reading it on the right-hand side raises `UnboundLocalError`. Using `global count` would "work" but creates hidden shared state. The better design takes the running count as a parameter and returns the new one: `def add_one(count): return count + 1`, called as `count = add_one(count)`. (Objective 2.)

4. `__name__` is `"__main__"` when the file is run directly and the module name when it is imported, so the guard runs `main()` only in the first case. Without it, importing the file executes the program (arguments read, output printed, possibly `sys.exit` or an action such as a deployment), so its functions cannot be reused or tested. (Objective 3.)

5. Your `socket.py` is in the folder of the script (first on `sys.path`), so `import socket` loaded your file instead of the standard-library module, which has no `create_connection`. Rename your file (and delete the stale `__pycache__` entry); `python3 -c "import socket; print(socket.__file__)"` shows which file was loaded.

6. (a) `double` is pure: its result depends only on `x` and it changes nothing. (b) `log` is not pure: its effect is output (a side effect). (c) `now_str` is not pure: the result depends on the clock, so the same call returns different values. Pass the datetime in as a parameter to make (c) pure.

7. ```python
   from datetime import datetime, timezone

   def parse_ts(text: str) -> int:
       """Return the UTC hour of a timestamp like '10/Nov/2026:13:18:07 +0000'."""
       dt = datetime.strptime(text, "%d/%b/%Y:%H:%M:%S %z")
       return dt.astimezone(timezone.utc).hour
   ```
   `parse_ts("10/Nov/2026:13:18:07 +0000")` is `13`; with `+0200` it would be `11`. (Objective 4.)

8. `datetime(2026, 11, 13, 9, 30, tzinfo=timezone.utc).astimezone(ZoneInfo("Asia/Kolkata"))` gives `2026-11-13T15:00:00+05:30` (India is UTC+5:30 with no daylight saving). On Windows install the time-zone database with `python -m pip install tzdata`, because Windows has no IANA database for `zoneinfo` to read.

9. The function mixes logic with output and process control: it prints and exits, so the first critical mount ends the script and the result cannot be combined. Restructure: `check_disk(mount)` returns `(status, message)`, the caller collects the five results in a list and calls a summary function (worst status wins, one joined line), and only the script's `main()` prints and exits once. That is the shape of the lab's `checks.py`.
