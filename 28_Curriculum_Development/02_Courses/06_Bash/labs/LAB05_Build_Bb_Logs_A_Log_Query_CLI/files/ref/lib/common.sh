# shellcheck shell=bash
# lib/common.sh - helpers shared by the bb-* tools. Source it; do not run it.
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  echo "common.sh is a library: source it from a script instead of running it" >&2
  exit 1
fi

# log MESSAGE...: timestamped message on stderr (only when BB_VERBOSE=1)
log() {
  [[ ${BB_VERBOSE:-0} == 1 ]] || return 0
  printf '%(%Y-%m-%dT%H:%M:%S)T %s: %s\n' -1 "${PROG:-${0##*/}}" "$*" >&2
}

# warn MESSAGE...: message on stderr, always
warn() { printf '%s: %s\n' "${PROG:-${0##*/}}" "$*" >&2; }

# die STATUS MESSAGE...: message on stderr, then exit with STATUS
die() {
  local status=$1
  shift
  warn "$@"
  exit "$status"
}

# read_log FILE: print a log file to stdout, decompressing .gz files
read_log() {
  if [[ $1 == *.gz ]]; then gzip -dc -- "$1"; else cat -- "$1"; fi
}

# csv_field TEXT: TEXT as one CSV field (quoted, inner quotes doubled)
csv_field() {
  local s=${1//\"/\"\"}
  printf '"%s"' "$s"
}
