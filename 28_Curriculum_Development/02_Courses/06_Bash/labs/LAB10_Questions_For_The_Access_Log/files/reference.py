#!/usr/bin/env python3
"""C06-LAB10 reference answers, computed independently of any shell pipeline.

Usage: python3 reference.py ACCESS_LOG OUTDIR   -> writes OUTDIR/q01.txt ... q10.txt
Lines are written as "count value" (or as stated per question); the checker compares after squeezing blanks.
"""
import re
import sys
from collections import Counter

LINE = re.compile(r'^(\S+) \S+ \S+ \[\d\d/\w{3}/\d{4}:(\d\d):\d\d:\d\d [^\]]+\] '
                  r'"(\S+) (\S+) [^"]*" (\d{3}) \d+ "[^"]*" "([^"]*)" (\d+\.\d{3})$')

rows = []
with open(sys.argv[1], encoding="utf-8") as f:
    for line in f:
        m = LINE.match(line.rstrip("\n"))
        if not m:
            sys.exit(f"unparsed line: {line!r}")
        rows.append(m.groups())   # ip, hour, method, path, status, agent, time


def top(counter, n=None):
    # Ties broken like `sort -rn` under LC_ALL=C: by the whole "count value" text, descending.
    items = sorted(counter.items(), key=lambda kv: (kv[1], f"{kv[1]} {kv[0]}"), reverse=True)
    return [f"{c} {k}" for k, c in items[:n]]


ans = {}
ans["q01"] = top(Counter(r[0] for r in rows), 5)
ans["q02"] = top(Counter(r[4] for r in rows))
ans["q03"] = [str(sum(1 for r in rows if r[4].startswith("5")))]
tot, err = Counter(r[1] for r in rows), Counter(r[1] for r in rows if r[4].startswith("5"))
ans["q04"] = [f"{h} {tot[h]} {err.get(h, 0)}" for h in sorted(tot)]
slow = sorted(rows, key=lambda r: float(r[6]), reverse=True)[:5]
ans["q05"] = [f"{r[6]} {r[3]}" for r in slow]
ans["q06"] = [str(sum(1 for r in rows if r[5].startswith("curl/")))]
ans["q07"] = [str(len({r[0] for r in rows}))]
ans["q08"] = top(Counter(r[3] for r in rows if r[4] == "404"), 3)
ans["q09"] = [str(sum(1 for r in rows if r[2] == "POST" and r[3] == "/api/orders"))]
ans["q10"] = top(Counter(r[5] for r in rows), 3)

for q, lines in ans.items():
    with open(f"{sys.argv[2]}/{q}.txt", "w", newline="\n", encoding="utf-8") as out:
        out.write("\n".join(lines) + "\n")
