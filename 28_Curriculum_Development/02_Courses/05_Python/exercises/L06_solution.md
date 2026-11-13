# C05-L06 Practical assignment: reference solution

```python
#!/usr/bin/env python3
"""Report sizes under a log tree and write the report atomically as JSON.

Usage: disk_report.py ROOT OUTPUT_JSON [--days N]
"""
import argparse
import json
import os
import sys
import tempfile
import time
from pathlib import Path


def human(n: int) -> str:
    """Format a byte count with 1024-based units, one decimal."""
    size = float(n)
    for unit in ("B", "KiB", "MiB", "GiB"):
        if size < 1024 or unit == "GiB":
            return f"{size:.0f} {unit}" if unit == "B" else f"{size:.1f} {unit}"
        size /= 1024


def write_atomic(path: Path, text: str) -> None:
    """Write text to path so a reader sees either the old file or the complete new one."""
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=".tmp-", suffix=".json")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        os.replace(tmp, path)
    except BaseException:
        Path(tmp).unlink(missing_ok=True)
        raise


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("root", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--days", type=int, default=7)
    args = parser.parse_args()
    if not args.root.is_dir():
        print(f"error: {args.root} is not a directory", file=sys.stderr)
        return 2

    cutoff = time.time() - args.days * 86400
    files = [p for p in args.root.rglob("*") if p.is_file()]
    stats = {p: p.stat() for p in files}
    per_dir: dict[str, int] = {}
    for p, st in stats.items():
        top = p.relative_to(args.root).parts[0] if len(p.relative_to(args.root).parts) > 1 else "."
        per_dir[top] = per_dir.get(top, 0) + st.st_size
    largest = sorted(files, key=lambda p: (-stats[p].st_size, p.name))[:3]
    old = sorted(p.relative_to(args.root).as_posix() for p, st in stats.items() if st.st_mtime < cutoff)

    report = {
        "files": len(files),
        "total_bytes": sum(st.st_size for st in stats.values()),
        "bytes_per_directory": dict(sorted(per_dir.items())),
        "largest": [p.relative_to(args.root).as_posix() for p in largest],
        "older_than_days": args.days,
        "older_files": old,
    }
    write_atomic(args.output, json.dumps(report, indent=2) + "\n")

    print(f"{report['files']} files, {human(report['total_bytes'])} total")
    for name, size in report["bytes_per_directory"].items():
        print(f"  {name}: {human(size)}")
    print("largest:", ", ".join(report["largest"]))
    print(f"older than {args.days} days: {len(old)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
```

Run on the tree from `make_tree.py` (CPython 3.13):

```text
$ python3 make_tree.py tree
created 8 files under tree
$ python3 disk_report.py tree out.json --days 7; echo "exit $?"
8 files, 58.9 KiB total
  menu-api: 4.1 KiB
  orders-api: 20.5 KiB
  web: 34.3 KiB
largest: web/access-20261111.log, web/access-20261030.log, orders-api/app-20261105.log
older than 7 days: 5
exit 0
$ cat out.json
{
  "files": 8,
  "total_bytes": 60300,
  "bytes_per_directory": {
    "menu-api": 4200,
    "orders-api": 21000,
    "web": 35100
  },
  "largest": [
    "web/access-20261111.log",
    "web/access-20261030.log",
    "orders-api/app-20261105.log"
  ],
  "older_than_days": 7,
  "older_files": [
    "menu-api/app-20261031.log",
    "orders-api/app-20261101.log",
    "orders-api/app-20261105.log",
    "web/access-20261030.log",
    "web/notes.txt"
  ]
}
$ python3 disk_report.py nope out.json; echo "exit $?"
error: nope is not a directory
exit 2
```

Totals check: 5000 + 9000 + 7000 + 1200 + 3000 + 20000 + 15000 + 100 = 60,300 bytes = 58.9 KiB; `web` 35,100 B = 34.3 KiB; `orders-api` 21,000 B = 20.5 KiB; `menu-api` 4,200 B = 4.1 KiB. Files older than 7 days have ages 8, 12, 13, 14 and 30 days: five.

## Marking notes

- `pathlib` (`rglob`, `stat`, `relative_to`) throughout; no `os.walk`, no `subprocess`, no reading of file contents.
- Each file is `stat()`ed once and the results reused (the `stats` dictionary).
- The JSON is written through the temporary-file-plus-`os.replace` pattern, with cleanup in an `except BaseException` branch; reject `open(output, "w")` directly.
- Paths in the report are relative and use `/` (`as_posix()`), so the report is the same on Windows and Linux.
- Deterministic: sorted directory names and `(-size, name)` for the largest; reject unsorted `rglob` order leaking into output.
- Exit code 2 and a message on **stderr** for a missing root.
- Common defects: counting directories as files (missing `is_file()`), 1000-based units, comparing `st_mtime` with `<=` instead of `<` (an exactly 7-day-old file is not "older than 7 days"), and forgetting `.` for files directly under `ROOT` (the sample tree has none; hidden tests may add one).
