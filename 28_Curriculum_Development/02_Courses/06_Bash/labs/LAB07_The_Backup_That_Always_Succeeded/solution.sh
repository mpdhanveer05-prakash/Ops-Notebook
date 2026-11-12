#!/usr/bin/env bash
# C06-LAB07 reference solution: install the fixed backup.sh into ~/c06-lab07.
set -euo pipefail
work="$HOME/c06-lab07"
[[ -d $work ]] || { echo "run setup.sh first" >&2; exit 1; }
cat >"$work/backup.sh" <<'EOF'
#!/usr/bin/env bash
#
# backup.sh - nightly backup of the Brewbase menu data.
#
# Config:  BACKUP_CONF (default ~/c06-lab07/backup.conf) must set SRC_DIR, DEST_DIR and PRUNE_DIR.
# Exit status: 0 backup written and verified, 1 backup failed, 2 configuration error
#
set -euo pipefail
shopt -s inherit_errexit

readonly EXIT_FAIL=1 EXIT_CONFIG=2
die() { local status=$1; shift; printf 'backup.sh: ERROR: %s\n' "$*" >&2; exit "$status"; }

conf=${BACKUP_CONF:-$HOME/c06-lab07/backup.conf}
[[ -r $conf ]] || die "$EXIT_CONFIG" "cannot read config $conf"
# shellcheck source=/dev/null
source "$conf"
# Every setting is required: an empty value here would turn paths below into something else.
for name in SRC_DIR DEST_DIR PRUNE_DIR; do
  [[ -n ${!name-} ]] || die "$EXIT_CONFIG" "$name is not set in $conf"
done
[[ -d $SRC_DIR ]] || die "$EXIT_FAIL" "source directory $SRC_DIR does not exist"
[[ -d $DEST_DIR ]] || die "$EXIT_FAIL" "destination directory $DEST_DIR does not exist"

stamp=$(date +%Y%m%d-%H%M%S)
archive="$DEST_DIR/menu-$stamp.tar.gz"

make_archive() {
  if ! tar -C "$(dirname "$SRC_DIR")" -cf - "$(basename "$SRC_DIR")" | gzip >"$archive"; then
    local codes=("${PIPESTATUS[@]}")
    rm -f -- "$archive"
    die "$EXIT_FAIL" "creating $archive failed (tar exit ${codes[0]}, gzip exit ${codes[1]})"
  fi
}

verify_archive() {
  local files
  files=$(tar -tzf "$archive" | wc -l) || die "$EXIT_FAIL" "cannot list $archive (corrupt archive?)"
  ((files > 0)) || die "$EXIT_FAIL" "$archive is empty"
  echo "archive holds $files entries"
}

prune_old() {
  # remove last night's staging copy - never the backups folder itself
  rm -rf -- "${DEST_DIR:?}/${PRUNE_DIR:?}"
}

make_archive
verify_archive
prune_old
echo "backup OK: $archive"
EOF
chmod 0755 "$work/backup.sh"
echo "Fixed backup.sh installed in $work"
