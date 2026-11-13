"""Create a Brewbase log directory for C05-LAB06.

Usage: python3 make_logs.py LOGDIR MANIFEST

LOGDIR/<service>/<service>-YYYYMMDD.log for 3 services and 15 days (today and 14 days back).
Each file's modification time is set to its day (minus one hour, so ages are never on a boundary).
MANIFEST (JSON) records the SHA-256 of every file so a checker can prove archives are intact.
Content is deterministic per file name; only the dates depend on today's date.
"""
import hashlib
import json
import os
import random
import sys
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path

SERVICES = ["orders-api", "menu-api", "web"]
DAYS = 15


def main() -> None:
    logdir, manifest = Path(sys.argv[1]), Path(sys.argv[2])
    now = time.time()
    today = datetime.fromtimestamp(now, tz=timezone.utc).date()
    sums = {}
    for service in SERVICES:
        (logdir / service).mkdir(parents=True, exist_ok=True)
        for age in range(DAYS):
            day = today - timedelta(days=age)
            name = f"{service}-{day:%Y%m%d}.log"
            rng = random.Random(f"{service}-{age}")
            lines = []
            for i in range(rng.randint(40, 80)):
                level = rng.choice(["INFO"] * 18 + ["WARN", "ERROR"])
                lines.append(f"{day}T{i // 60:02d}:{i % 60:02d}:00Z {level} {service} "
                             f"req={rng.getrandbits(32):08x} latency_ms={rng.randint(3, 900)}\n")
            path = logdir / service / name
            path.write_text("".join(lines), encoding="utf-8", newline="\n")
            mtime = now - age * 86400 - 3600
            os.utime(path, (mtime, mtime))
            sums[f"{service}/{name}"] = hashlib.sha256(path.read_bytes()).hexdigest()
    manifest.write_text(json.dumps(sums, indent=1, sort_keys=True) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
