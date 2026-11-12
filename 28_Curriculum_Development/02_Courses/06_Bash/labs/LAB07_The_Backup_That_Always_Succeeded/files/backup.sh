#!/usr/bin/env bash
# backup.sh - nightly backup of the Brewbase menu data (C06-LAB07: the script as you found it)
# Config: BACKUP_CONF (default ~/c06-lab07/backup.conf) sets SRC_DIR, DEST_DIR and PRUNE_DIR.
set -e
conf=${BACKUP_CONF:-$HOME/c06-lab07/backup.conf}
# shellcheck source=/dev/null
source "$conf"
stamp=$(date +%Y%m%d-%H%M%S)
archive="$DEST_DIR/menu-$stamp.tar.gz"

make_archive() {
  tar -C "$(dirname "$SRC_DIR")" -cf - "$(basename "$SRC_DIR")" | gzip > "$archive"
}

verify_archive() {
  local files=$(tar -tzf "$archive" | wc -l)
  echo "archive holds $files entries"
}

prune_old() {
  # remove last night's staging copy
  rm -rf "$DEST_DIR/$PRUNE_DIR"
}

make_archive
verify_archive
prune_old
echo "backup OK: $archive"
