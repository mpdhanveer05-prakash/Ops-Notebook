"""Run verify_backups.py against a healthy backup directory and three injected faults; print PASS/FAIL lines.

Usage: python3 fault_harness.py PATH/TO/verify_backups.py PATH/TO/make_backups.py
"""
import os
import subprocess
import sys
import tempfile

script, maker = sys.argv[1], sys.argv[2]
CASES = [  # fault, expected exit code, text that must appear on stderr (the cause), description
    ("healthy", 0, None, "healthy backups"),
    ("missing", 1, "orders-db.sql.gz", "A: a backup file is missing"),
    ("corrupt", 1, "menu-db.sql.gz", "B: a backup is damaged (checksum mismatch)"),
    ("bad-manifest", 2, "manifest", "C: the manifest cannot be decoded as UTF-8"),
]
for fault, want_rc, cause, label in CASES:
    with tempfile.TemporaryDirectory() as d:
        subprocess.run([sys.executable, maker, d, fault], check=True)
        r = subprocess.run([sys.executable, script], env=dict(os.environ, BACKUP_DIR=d),
                           capture_output=True, text=True, timeout=60)
        out, err = r.stdout.strip(), r.stderr.strip()
        problems = []
        if r.returncode != want_rc:
            problems.append(f"exit {r.returncode}, want {want_rc}")
        if fault == "healthy":
            if "3 backups" not in out:
                problems.append(f"stdout should report 3 backups verified, got {out!r}")
        else:
            if "OK" in out:
                problems.append(f"still prints OK: {out!r}")
            if cause.lower() not in err.lower():
                problems.append(f"stderr should log the cause mentioning {cause!r}, got {err[-200:]!r}")
            if "Traceback" in err:
                problems.append("crashed with a traceback instead of logging the cause")
        print(("FAIL " if problems else "PASS ") + label + (": " + "; ".join(problems) if problems else f": exit {r.returncode}"))
