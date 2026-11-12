#!/usr/bin/env bash
# C06-LAB07 check: run ~/c06-lab07/backup.sh (or LAB07_SCRIPT=path) once normally and with four injected
# failures, each in a fresh sandbox, and require a non-zero exit and a clear message for every failure.
#   bash check.sh            the harness (after setup.sh it must FAIL; after your fixes it must PASS)
#   bash check.sh --cleaned  confirm cleanup.sh removed ~/c06-lab07
# shellcheck disable=SC2015  # pass and fail always return 0
set -euo pipefail
script=${LAB07_SCRIPT:-$HOME/c06-lab07/backup.sh}
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  [[ -e $HOME/c06-lab07 ]] && fail "$HOME/c06-lab07 still exists" || pass "$HOME/c06-lab07 removed"
  exit $((fails > 0))
fi
[[ -f $script ]] || { echo "FAIL $script not found (run setup.sh)"; exit 1; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
real_tar=$(command -v tar)

# sandbox NAME: fresh menu data, a backups folder with an older archive, a config; prints the config path
sandbox() {
  local s="$tmp/$1"
  mkdir -p "$s/menu/items" "$s/backups/staging" "$s/shims"
  printf '%s\n' "espresso,2.40" "flat white,3.10" >"$s/menu/items/drinks.csv"
  echo "older archive" >"$s/backups/menu-20261101-020000.tar.gz.keep"
  echo "staging" >"$s/backups/staging/menu.tmp"
  printf 'SRC_DIR=%q\nDEST_DIR=%q\nPRUNE_DIR=staging\n' "$s/menu" "$s/backups" >"$s/backup.conf"
}
# run NAME: run the script against sandbox NAME (with its shims first in PATH)
run() {
  local s="$tmp/$1"
  (cd "$s" && BACKUP_CONF="$s/backup.conf" PATH="$s/shims:$PATH" bash "$script") >"$s/out" 2>"$s/err"
}
said_ok() { grep -qi 'backup OK' "$tmp/$1/out"; }

# 0 normal run
sandbox normal
run normal && rc=0 || rc=$?
a=$(find "$tmp/normal/backups" -name 'menu-2*.tar.gz' -size +0 | head -n 1)
if [[ $rc -eq 0 && -n $a ]] && "$real_tar" -tzf "$a" | grep -q 'menu/items/drinks.csv'; then pass "normal run: exit 0 and a real archive"
else fail "normal run: exit $rc, archive '${a:-none}' (stderr: $(head -n 2 "$tmp/normal/err"))"; fi

# A source directory missing: tar fails inside the tar | gzip pipeline
sandbox nosrc
sed -i "s|^SRC_DIR=.*|SRC_DIR=$tmp/nosrc/menu-renamed|" "$tmp/nosrc/backup.conf"
run nosrc && rc=0 || rc=$?
[[ $rc -ne 0 ]] && ! said_ok nosrc && [[ -s $tmp/nosrc/err ]] \
  && pass "A missing source: exit $rc, no 'backup OK', message on stderr" \
  || fail "A missing source: exit $rc; the failure was hidden (tar | gzip without pipefail?)"

# B compression fails (disk full, gzip missing...)
sandbox nogzip
printf '#!/bin/sh\necho "gzip: simulated failure" >&2\ncat >/dev/null\nexit 1\n' >"$tmp/nogzip/shims/gzip"
chmod +x "$tmp/nogzip/shims/gzip"
run nogzip && rc=0 || rc=$?
[[ $rc -ne 0 ]] && ! said_ok nogzip && pass "B gzip fails: exit $rc, no 'backup OK'" \
  || fail "B gzip fails: exit $rc; the failure was hidden"

# C the archive cannot be listed (corrupt): verify must fail, not be masked by local
sandbox corrupt
printf '#!/bin/sh\ncase " $* " in *" -tzf "*|*" -t "*) echo "tar: simulated corrupt archive" >&2; exit 2 ;; esac\nexec %q "$@"\n' "$real_tar" >"$tmp/corrupt/shims/tar"
chmod +x "$tmp/corrupt/shims/tar"
run corrupt && rc=0 || rc=$?
[[ $rc -ne 0 ]] && ! said_ok corrupt && pass "C verify fails: exit $rc, no 'backup OK'" \
  || fail "C verify fails: exit $rc; the failing check was masked (local x=\$(...)?)"

# D PRUNE_DIR missing from the config: must stop, must not delete the backups folder
sandbox noprune
sed -i '/^PRUNE_DIR=/d' "$tmp/noprune/backup.conf"
run noprune && rc=0 || rc=$?
if [[ -f $tmp/noprune/backups/menu-20261101-020000.tar.gz.keep ]]; then keep=yes; else keep=no; fi
[[ $rc -ne 0 && $keep == yes ]] && grep -q PRUNE_DIR "$tmp/noprune/err" \
  && pass "D PRUNE_DIR unset: exit $rc, older archives kept, message names PRUNE_DIR" \
  || fail "D PRUNE_DIR unset: exit $rc, older archives kept: $keep, stderr: $(head -n 1 "$tmp/noprune/err")"

if command -v shellcheck >/dev/null; then
  shellcheck -x "$script" >/dev/null 2>&1 && pass "shellcheck: no findings" || fail "shellcheck: findings; run shellcheck $script"
else fail "shellcheck: not installed"; fi

if ((fails == 0)); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
