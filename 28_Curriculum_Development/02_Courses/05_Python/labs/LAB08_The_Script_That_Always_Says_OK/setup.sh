#!/usr/bin/env bash
# C05-LAB08 setup: install verify_backups.py "as found" in ~/c05-lab08 with a backups/ directory to try it on.
# Re-running restores the faulty script (your copy is saved as verify_backups.py.mine if it differs).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab08"
PY="${PYTHON:-python3}"
mkdir -p "$work"
if [[ -f $work/verify_backups.py ]] && ! cmp -s "$work/verify_backups.py" "$here/files/verify_backups.py"; then
  cp "$work/verify_backups.py" "$work/verify_backups.py.mine"
fi
cp "$here/files/verify_backups.py" "$here/files/make_backups.py" "$work/"
chmod +x "$work/verify_backups.py"
rm -rf "$work/backups"
"$PY" "$work/make_backups.py" "$work/backups" missing
echo "Installed $work/verify_backups.py. orders-db.sql.gz is missing from $work/backups, yet:"
(cd "$work" && BACKUP_DIR="$work/backups" "$PY" verify_backups.py; echo "exit status $?")
