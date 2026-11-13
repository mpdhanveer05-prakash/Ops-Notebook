#!/usr/bin/env bash
# C05-LAB08 reference solution: installs the fixed verify_backups.py and an incident note in ~/c05-lab08.
set -euo pipefail
work="$HOME/c05-lab08"
mkdir -p "$work"
cat > "$work/verify_backups.py" <<'PYEOF'
#!/usr/bin/env python3
"""Verify last night's Brewbase database backups against the manifest the backup job writes.

Monitoring runs this at 06:00 and alerts when the exit code is not 0.
Usage: BACKUP_DIR=/var/backups/brewbase verify_backups.py
Exit codes: 0 all backups verified, 1 at least one backup missing or damaged, 2 cannot verify at all.
Set LOG_LEVEL=DEBUG for more detail.
"""
import hashlib
import logging
import os
import sys

log = logging.getLogger("verify_backups")

OK, PROBLEMS, CANNOT_VERIFY = 0, 1, 2


class ManifestError(Exception):
    """The manifest is missing, unreadable or malformed, so nothing can be verified."""


def load_manifest(path: str) -> list[tuple[str, int, str]]:
    """Return (name, size, sha256) entries; raise ManifestError with the reason if that is impossible."""
    entries = []
    try:
        with open(path, encoding="utf-8") as f:
            for lineno, line in enumerate(f, 1):
                if line.startswith("#") or not line.strip():
                    continue
                try:
                    name, size, digest = line.split()
                    entries.append((name, int(size), digest))
                except ValueError as exc:
                    raise ManifestError(f"{path} line {lineno} is malformed: {line.strip()!r}") from exc
    except (OSError, UnicodeDecodeError) as exc:
        raise ManifestError(f"cannot read {path}: {exc}") from exc
    if not entries:
        raise ManifestError(f"{path} lists no backups")
    return entries


def sha256(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(65536), b""):
            h.update(block)
    return h.hexdigest()


def verify(backup_dir: str, entries: list[tuple[str, int, str]]) -> int:
    """Check every entry; log each problem and return how many backups failed."""
    failed = 0
    for name, size, digest in entries:
        path = os.path.join(backup_dir, name)
        try:
            actual_size = os.path.getsize(path)
            if actual_size != size:
                log.error("%s: size %d, manifest says %d", name, actual_size, size)
                failed += 1
            elif sha256(path) != digest:
                log.error("%s: checksum mismatch (file is damaged)", name)
                failed += 1
            else:
                log.debug("%s: ok", name)
        except FileNotFoundError:
            log.error("%s: missing from %s", name, backup_dir)
            failed += 1
        except OSError as exc:
            log.error("%s: cannot read: %s", name, exc)
            failed += 1
    return failed


def main() -> int:
    logging.basicConfig(level=os.environ.get("LOG_LEVEL", "INFO"),
                        format="%(asctime)s %(levelname)s %(name)s: %(message)s")
    backup_dir = os.environ.get("BACKUP_DIR", "/var/backups/brewbase")
    try:
        entries = load_manifest(os.path.join(backup_dir, "manifest.txt"))
    except ManifestError as exc:
        log.critical("cannot verify backups: %s", exc)
        return CANNOT_VERIFY
    failed = verify(backup_dir, entries)
    if failed:
        print(f"backup verification FAILED: {failed} of {len(entries)} backups missing or damaged")
        return PROBLEMS
    print(f"backup verification OK: {len(entries)} backups verified")
    return OK


if __name__ == "__main__":
    sys.exit(main())
PYEOF
chmod +x "$work/verify_backups.py"
cat > "$work/INCIDENT.md" <<'MDEOF'
# Incident note: backup verification always reported OK

- Impact: monitoring was green for weeks while the restore drill found backups missing; no failure would have alerted.
- Cause 1: the manifest was opened with encoding="ascii"; its UTF-8 header ("Zürich") raised UnicodeDecodeError, which a bare except turned into an empty list, so 0 backups were checked.
- Cause 2: per-backup errors (missing file) were swallowed with except Exception: continue, and the problem count was never used.
- Cause 3: the script always called sys.exit(0) and printed OK, so cron and monitoring could not see failures.
- Fix: read as UTF-8, catch only specific exceptions, log each problem with logging, exit 1 for bad backups and 2 when nothing can be verified; check.sh now injects all three faults.
MDEOF
echo "Installed the fixed $work/verify_backups.py and $work/INCIDENT.md"
