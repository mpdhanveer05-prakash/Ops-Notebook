# C05-L02 Practical assignment: reference solution

```python
#!/usr/bin/env python3
"""Summarise `df -P -B1` output: mount, used/size in GiB and percentage used, with a warning mark."""
import os
import sys

GIB = 1024 ** 3
path = sys.argv[1] if len(sys.argv) > 1 else "df.txt"
warn = float(os.environ.get("DF_WARN", "80"))

with open(path, encoding="utf-8") as f:
    lines = f.read().splitlines()

for line in lines[1:]:                      # skip the header
    fields = line.split()
    if len(fields) < 6:
        continue                            # blank or wrapped line
    size, used, mount = int(fields[1]), int(fields[2]), fields[5]
    pct = used / size * 100 if size else 0.0
    mark = "  <-- WARN" if pct >= warn else ""
    print(f"{mount:<20} {used / GIB:6.1f}/{size / GIB:<6.1f} GiB {pct:5.1f}%{mark}")
```

Output for the sample in the hints file (recorded with CPython 3.13):

```text
/run                    0.0/0.4    GiB   0.4%
/                      25.2/29.4   GiB  85.9%  <-- WARN
/dev/shm                0.0/1.9    GiB   0.0%
/boot                   0.2/1.9    GiB   9.7%
/var/lib/brewbase      41.8/50.0   GiB  83.6%  <-- WARN
```

With `DF_WARN=x` the script stops on line 8 with `ValueError: could not convert string to float: 'x'`.

## Marking notes

- Percentages must be computed from the numbers (`/` shows 85.9 %, while `df`'s own column says 91 % because it divides by `used + available`; see hint 4). Copying the Capacity column does not meet the criterion.
- Accept `int` or `float` for `DF_WARN`; the default must apply when it is unset.
- `if size else 0.0` avoids a `ZeroDivisionError` on pseudo-filesystems that report size 0; a solution that skips such lines is equally good.
- Field widths may differ slightly as long as columns line up.
- No `re` import; `split()` without an argument (not `split(" ")`) is required because `df` pads with several spaces.
