"""Create a healthy Brewbase backup directory with a UTF-8 manifest, or inject one fault.

Usage: python3 make_backups.py DIR [healthy|missing|corrupt|bad-manifest]
"""
import hashlib
import random
import sys
from pathlib import Path

BACKUPS = ["orders-db.sql.gz", "menu-db.sql.gz", "inventory-db.sql.gz"]


def main() -> None:
    root = Path(sys.argv[1])
    fault = sys.argv[2] if len(sys.argv) > 2 else "healthy"
    root.mkdir(parents=True, exist_ok=True)
    lines = ["# Brewbase nightly backups, written by the backup job on db-prod-01 (Zürich data centre)",
             "# name size sha256"]
    for i, name in enumerate(BACKUPS):
        data = random.Random(i).randbytes(4096 * (i + 2))
        (root / name).write_bytes(data)
        lines.append(f"{name} {len(data)} {hashlib.sha256(data).hexdigest()}")
    text = "\n".join(lines) + "\n"
    (root / "manifest.txt").write_text(text, encoding="utf-8")

    if fault == "missing":
        (root / "orders-db.sql.gz").unlink()
    elif fault == "corrupt":
        p = root / "menu-db.sql.gz"
        data = bytearray(p.read_bytes())
        data[100] ^= 0xFF                                    # same size, different content
        p.write_bytes(bytes(data))
    elif fault == "bad-manifest":
        # An old backup job wrote the manifest in Latin-1, and a line got cut off.
        (root / "manifest.txt").write_bytes(text.encode("latin-1") + b"inventory-db.sql.gz 12")
    elif fault != "healthy":
        sys.exit(f"unknown fault {fault}")


if __name__ == "__main__":
    main()
