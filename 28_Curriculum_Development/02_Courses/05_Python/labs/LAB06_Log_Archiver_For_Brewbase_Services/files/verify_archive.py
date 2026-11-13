"""Run the learner's archive_logs.py in a sandbox and print PASS/FAIL lines.

Usage: python3 verify_archive.py PATH/TO/archive_logs.py PATH/TO/make_logs.py
Scenario: 3 services x 15 daily logs; run with --days 3 --keep 5.
Expected: per service, the 3 newest .log files (ages 0-2 days) stay; archive/ holds the 5 newest
compressed older days (ages 3-7) whose content matches the originals; ages 8-14 are gone.
"""
import gzip
import hashlib
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

script, maker = sys.argv[1], sys.argv[2]
fails = 0


def report(ok: bool, text: str) -> None:
    global fails
    print(("PASS " if ok else "FAIL ") + text)
    fails += not ok


def snapshot(root: Path) -> dict:
    """Map every file under root to (size, mtime in whole seconds, sha256)."""
    snap = {}
    for p in sorted(root.rglob("*")):
        if p.is_file():
            st = p.stat()
            snap[p.relative_to(root).as_posix()] = (st.st_size, int(st.st_mtime),
                                                   hashlib.sha256(p.read_bytes()).hexdigest())
    return snap


def run(logdir: Path, *extra: str) -> subprocess.CompletedProcess:
    return subprocess.run([sys.executable, script, str(logdir), "--days", "3", "--keep", "5", *extra],
                          capture_output=True, text=True, timeout=60)


with tempfile.TemporaryDirectory() as tmp:
    logdir, manifest = Path(tmp) / "logs", Path(tmp) / "manifest.json"
    subprocess.run([sys.executable, maker, str(logdir), str(manifest)], check=True)
    sums = json.loads(manifest.read_text(encoding="utf-8"))
    names = sorted(sums)  # service/service-YYYYMMDD.log, oldest first within a service

    before = snapshot(logdir)
    r = run(logdir, "--dry-run")
    report(r.returncode == 0, f"--dry-run exits 0 (got {r.returncode}) {r.stderr.strip()[-300:]}")
    report(snapshot(logdir) == before, "--dry-run changes nothing")
    report(bool(r.stdout.strip()), "--dry-run prints what it would do")

    r = run(logdir)
    report(r.returncode == 0, f"first run exits 0 (got {r.returncode}) {r.stderr.strip()[-300:]}")
    for service in ("orders-api", "menu-api", "web"):
        mine = [n for n in names if n.startswith(service + "/")]
        keep_plain, archived, gone = mine[-3:], mine[-8:-3], mine[:-8]
        plain_ok = all((logdir / n).is_file() for n in keep_plain)
        report(plain_ok, f"{service}: the 3 newest logs (younger than 3 days) are untouched")
        arch_dir = logdir / service / "archive"
        found = sorted(p.name for p in arch_dir.glob("*.gz")) if arch_dir.is_dir() else []
        want = sorted(Path(n).name + ".gz" for n in archived)
        report(found == want, f"{service}: archive/ holds exactly the 5 newest archives {want[0]}..{want[-1]}"
               + ("" if found == want else f" (found {found})"))
        intact = all((arch_dir / (Path(n).name + ".gz")).is_file()
                     and hashlib.sha256(gzip.decompress((arch_dir / (Path(n).name + ".gz")).read_bytes())).hexdigest()
                     == sums[n] for n in archived)
        report(intact, f"{service}: archived content matches the original logs")
        leftovers = [n for n in archived + gone if (logdir / n).exists()]
        report(not leftovers, f"{service}: originals of archived and pruned days are removed"
               + ("" if not leftovers else f" (still there: {leftovers[:3]})"))
        stray = [p.name for p in (logdir / service).rglob("*") if p.is_file()
                 and not (p.name.endswith(".log") or p.name.endswith(".log.gz"))]
        report(not stray, f"{service}: no temporary files left behind" + ("" if not stray else f" ({stray[:3]})"))

    after_first = snapshot(logdir)
    r = run(logdir)
    report(r.returncode == 0, f"second run exits 0 (got {r.returncode})")
    report(snapshot(logdir) == after_first, "second run changes nothing (idempotent)")

sys.exit(1 if fails else 0)
