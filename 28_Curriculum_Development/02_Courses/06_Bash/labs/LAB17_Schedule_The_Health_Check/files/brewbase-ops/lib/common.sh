# lib/common.sh - helpers shared by the brewbase-ops scripts (C06). Source it; do not run it.
# shellcheck shell=bash

# die MESSAGE [CODE]: print "PROG: MESSAGE" to stderr and exit with CODE (default 1).
die() {
  printf '%s: %s\n' "${PROG:-${0##*/}}" "$1" >&2
  exit "${2:-1}"
}

# warn MESSAGE: print "PROG: MESSAGE" to stderr and carry on.
warn() {
  printf '%s: %s\n' "${PROG:-${0##*/}}" "$1" >&2
}

# need_cmd NAME...: stop with exit code 4 and a clear message if a command is missing.
need_cmd() {
  local c
  for c in "$@"; do
    command -v "$c" >/dev/null 2>&1 || die "missing dependency '$c' (install it, then retry)" 4
  done
}

# is_level WORD: true if WORD is one of the log levels the Brewbase services write.
is_level() {
  case $1 in
    DEBUG | INFO | WARN | ERROR) return 0 ;;
    *) return 1 ;;
  esac
}

# is_date WORD: true if WORD looks like YYYY-MM-DD.
is_date() {
  [[ $1 =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]
}
