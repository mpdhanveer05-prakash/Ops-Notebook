# lib/config.sh - load brewbase-ops settings. Source it; do not run it.
# shellcheck shell=bash

# Default: etc/ops.conf next to the installed toolkit; override with BB_OPS_CONF.
_bb_lib_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
BB_OPS_CONF=${BB_OPS_CONF:-$_bb_lib_dir/../etc/ops.conf}

# load_config: read KEY=value lines from $BB_OPS_CONF into BB_* variables.
load_config() {
  local key value
  [[ -r $BB_OPS_CONF ]] || die "cannot read configuration $BB_OPS_CONF" 1
  while IFS='=' read -r key value; do
    [[ -z $key || $key == \#* ]] && continue
    printf -v "BB_${key^^}" '%s' "$value"
  done <"$BB_OPS_CONF"
}
