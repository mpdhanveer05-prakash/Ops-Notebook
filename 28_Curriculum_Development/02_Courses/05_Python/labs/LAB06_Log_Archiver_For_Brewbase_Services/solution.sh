#!/usr/bin/env bash
# C05-LAB06 reference solution: writes ~/c05-lab06/archive_logs.py.
set -euo pipefail
work="$HOME/c05-lab06"
mkdir -p "$work"
cat > "$work/archive_logs.py" <<'PYEOF'
#!/usr/bin/env python3
"""Compress Brewbase service logs older than N days and keep the newest M archives.

Usage: archive_logs.py LOGDIR [--days N] [--keep M] [--dry-run]
Layout: LOGDIR/<service>/<service>-YYYYMMDD.log  ->  LOGDIR/<service>/archive/<service>-YYYYMMDD.log.gz
Safe to run repeatedly: a second run with the same arguments changes nothing.
"""
import argparse
import gzip
import os
import shutil
import sys
import tempfile
import time
from pathlib import Path


def compress(src: Path, dest: Path) -> None:
    """Gzip src to dest atomically (temporary file + os.replace), keep its mtime, then delete src."""
    fd, tmp_name = tempfile.mkstemp(dir=dest.parent, prefix=".tmp-", suffix=".gz")
    try:
        with os.fdopen(fd, "wb") as raw, gzip.GzipFile(filename=src.name, mode="wb", fileobj=raw,
                                                      mtime=int(src.stat().st_mtime)) as gz, \
                src.open("rb") as f:
            shutil.copyfileobj(f, gz)
        shutil.copystat(src, tmp_name)
        os.replace(tmp_name, dest)
    except BaseException:
        Path(tmp_name).unlink(missing_ok=True)
        raise
    src.unlink()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("logdir", type=Path)
    parser.add_argument("--days", type=int, default=7, help="compress logs older than this many days")
    parser.add_argument("--keep", type=int, default=5, help="archives to keep per service")
    parser.add_argument("--dry-run", action="store_true", help="print the plan, change nothing")
    args = parser.parse_args()

    if not args.logdir.is_dir():
        print(f"error: {args.logdir} is not a directory", file=sys.stderr)
        return 2
    cutoff = time.time() - args.days * 86400
    prefix = "would " if args.dry_run else ""

    for service_dir in sorted(p for p in args.logdir.iterdir() if p.is_dir()):
        archive = service_dir / "archive"
        planned = []                              # archives that exist or would exist after this run
        for log in sorted(service_dir.glob("*.log")):
            if log.stat().st_mtime < cutoff:
                dest = archive / (log.name + ".gz")
                print(f"{prefix}compress {log} -> {dest}")
                planned.append(dest)
                if not args.dry_run:
                    archive.mkdir(exist_ok=True)
                    compress(log, dest)
        existing = set(archive.glob("*.log.gz")) if archive.is_dir() else set()
        all_archives = sorted(existing | set(planned), key=lambda p: p.name)
        for old in all_archives[:-args.keep] if args.keep > 0 else all_archives:
            print(f"{prefix}delete {old}")
            if not args.dry_run:
                old.unlink(missing_ok=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
PYEOF
chmod +x "$work/archive_logs.py"
echo "Wrote $work/archive_logs.py"
