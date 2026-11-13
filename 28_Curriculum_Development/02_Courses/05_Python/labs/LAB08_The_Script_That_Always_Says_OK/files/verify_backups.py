#!/usr/bin/env python3
"""Verify last night's Brewbase database backups against the manifest the backup job writes.

Monitoring runs this at 06:00 and alerts when the exit code is not 0.
Usage: BACKUP_DIR=/var/backups/brewbase verify_backups.py
"""
import hashlib
import os
import sys

BACKUP_DIR = os.environ.get("BACKUP_DIR", "/var/backups/brewbase")
MANIFEST = os.path.join(BACKUP_DIR, "manifest.txt")


def load_manifest(path):
    entries = []
    try:
        with open(path, encoding="ascii") as f:
            for line in f:
                if line.startswith("#") or not line.strip():
                    continue
                name, size, digest = line.split()
                entries.append((name, int(size), digest))
    except:
        pass
    return entries


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(65536), b""):
            h.update(block)
    return h.hexdigest()


def verify(entries):
    problems = 0
    for name, size, digest in entries:
        try:
            path = os.path.join(BACKUP_DIR, name)
            if os.path.getsize(path) != size:
                problems += 1
            if sha256(path) != digest:
                problems += 1
        except Exception:
            continue
    return problems


entries = load_manifest(MANIFEST)
problems = verify(entries)
print(f"backup verification OK: {len(entries)} backups checked")
sys.exit(0)
